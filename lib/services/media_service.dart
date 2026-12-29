import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../core/exceptions.dart';
import '../core/preferences.dart';
import '../models/models.dart';
import 'media_compression_service.dart';

const CampusException _storageUnavailable = CampusException(
  'Photo and voice uploads need Firebase Storage. Enable Storage on the Spark plan, then try again.',
);

/// Handles compressed photo selection, voice note recording, and Firebase Storage uploads.
class MediaService {
  final ImagePicker _picker = ImagePicker();
  final AudioRecorder _recorder = AudioRecorder();
  FirebaseStorage get _storage => FirebaseStorage.instance;
  final MediaCompressionService _compression = MediaCompressionService();

  DateTime? _recordStart;
  String? _currentAudioPath;

  String _objectPath({
    required String scope,
    required String uid,
    required String fileName,
    String? conversationId,
  }) {
    if (scope == 'dm') {
      final cid = conversationId ?? '';
      if (cid.isEmpty) {
        throw const CampusException('Start the chat before sending media.');
      }
      return 'media/dm/$cid/$uid/$fileName';
    }
    return 'media/$scope/$uid/$fileName';
  }

  Future<void> _putBytes({
    required String objectPath,
    required Uint8List bytes,
    required String contentType,
    void Function(double progress)? onProgress,
  }) async {
    try {
      final ref = _storage.ref(objectPath);
      final task = ref.putData(
        bytes,
        SettableMetadata(contentType: contentType),
      );
      if (onProgress != null) {
        task.snapshotEvents.listen((snap) {
          if (snap.totalBytes > 0) {
            onProgress(snap.bytesTransferred / snap.totalBytes);
          }
        });
      }
      await task;
    } on FirebaseException catch (e) {
      throw _friendlyStorageError(e);
    } catch (e) {
      throw _friendlyStorageError(e);
    }
  }

  CampusException _friendlyStorageError(Object error) {
    if (error is CampusException) return error;
    final raw = error.toString().toLowerCase();
    if (error is FirebaseException) {
      final code = error.code.toLowerCase();
      if (code.contains('object-not-found') ||
          code.contains('bucket') ||
          code.contains('unauthorized') ||
          code.contains('unauthenticated') ||
          code == 'unknown' ||
          raw.contains('storage') ||
          raw.contains('404')) {
        return _storageUnavailable;
      }
    }
    if (raw.contains('storage') || raw.contains('bucket')) {
      return _storageUnavailable;
    }
    return const CampusException('Could not upload that file. Try again.');
  }

  Future<MediaPayload?> pickAndUploadImage({
    required String scope, // 'chitchats' | 'after_hours' | 'dm'
    required String uid,
    required bool viewOnce,
    String? conversationId,
    ImageSource source = ImageSource.gallery,
    void Function(double progress)? onProgress,
  }) async {
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 1280,
      maxHeight: 1280,
      imageQuality: 72,
    );
    if (picked == null) return null;

    var bytes = await picked.readAsBytes();
    var contentType = 'image/jpeg';
    var extension = 'jpg';
    final dataSaver = await CampusPreferences.hostelDataSaver();
    if (dataSaver || kIsWeb) {
      final compressed = await _compression.compressImageForUpload(
        inputBytes: bytes,
        localPath: picked.path,
        forceDataSaver: dataSaver,
      );
      bytes = compressed.bytes ?? bytes;
      contentType = compressed.mimeType;
      extension = contentType == 'image/webp' ? 'webp' : 'jpg';
    }

    if (bytes.length > 5 * 1024 * 1024) {
      throw const CampusException('Image must be under 5 MB.');
    }

    final fileName = '${DateTime.now().millisecondsSinceEpoch}.$extension';
    final objectPath = _objectPath(
      scope: scope,
      uid: uid,
      fileName: fileName,
      conversationId: conversationId,
    );
    await _putBytes(
      objectPath: objectPath,
      bytes: bytes,
      contentType: contentType,
      onProgress: onProgress,
    );
    final url = await _storage.ref(objectPath).getDownloadURL();
    return MediaPayload(
      url: url,
      type: 'image',
      mediaPath: objectPath,
      viewOnce: viewOnce,
    );
  }

  Future<bool> startVoiceRecording() async {
    if (!await _recorder.hasPermission()) {
      throw const CampusException('Microphone permission is required.');
    }
    final dataSaver = await CampusPreferences.hostelDataSaver();
    late final String path;
    if (kIsWeb) {
      path = 'gmcs_voice_${DateTime.now().millisecondsSinceEpoch}.wav';
    } else {
      final dir = await getTemporaryDirectory();
      path =
          '${dir.path}/gmcs_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    }
    _currentAudioPath = path;
    _recordStart = DateTime.now();
    await _recorder.start(
      RecordConfig(
        encoder: kIsWeb ? AudioEncoder.wav : AudioEncoder.aacLc,
        bitRate: dataSaver ? 32000 : 64000,
      ),
      path: path,
    );
    return true;
  }

  Future<MediaPayload?> stopAndUploadVoice({
    required String scope,
    required String uid,
    String? conversationId,
  }) async {
    final path = await _recorder.stop();
    final started = _recordStart;
    _recordStart = null;
    final targetPath = path ?? _currentAudioPath;
    if (targetPath == null || started == null) return null;

    final durationMs = DateTime.now().difference(started).inMilliseconds;
    Uint8List bytes;
    try {
      bytes = await XFile(targetPath).readAsBytes();
    } catch (_) {
      return null;
    }
    if (bytes.isEmpty || durationMs < 600) {
      return null;
    }
    if (bytes.length > 2 * 1024 * 1024) {
      throw const CampusException('Voice note is too large (max 2 MB).');
    }

    const extension = kIsWeb ? 'wav' : 'm4a';
    const contentType = kIsWeb ? 'audio/wav' : 'audio/mp4';
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.$extension';
    final objectPath = _objectPath(
      scope: scope,
      uid: uid,
      fileName: fileName,
      conversationId: conversationId,
    );
    await _putBytes(
      objectPath: objectPath,
      bytes: bytes,
      contentType: contentType,
    );
    final url = await _storage.ref(objectPath).getDownloadURL();
    return MediaPayload(
      url: url,
      mediaPath: objectPath,
      type: 'voice',
      audioDurationMs: durationMs,
    );
  }

  Future<void> cancelVoiceRecording() async {
    _recordStart = null;
    try {
      await _recorder.cancel();
    } catch (_) {}
  }

  void dispose() {
    _recorder.dispose();
  }
}
