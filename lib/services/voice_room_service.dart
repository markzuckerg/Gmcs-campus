import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/v5_models.dart';
import 'webrtc_audio_engine.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Chai Table Drop-In Voice Rooms Service
/// Manages ephemeral anonymous live audio rooms:
/// - Up to 8 concurrent speakers + unlimited listeners
/// - Raise-hand queue & host speaker promotion/demotion
/// - Mute state & speaking energy telemetry (VAD rings)
/// - WebRTC SDP/ICE signaling relay collection for peer/SFU audio transport
/// - Automatic room teardown when last participant leaves
/// ----------------------------------------------------------------------------
class VoiceRoomService extends ChangeNotifier {
  VoiceRoomService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final WebRtcAudioEngine rtc = WebRtcAudioEngine();

  static const int defaultMaxSpeakers = 8;
  static const List<String> vibeTags = [
    'Late Night Chai',
    'Exam Vent',
    'Guitar & Music',
    'Hostel Stories',
    'Clinical Q&A',
    'Unfiltered',
  ];

  String? _activeRoomId;
  String? _activeRoomTitle;
  bool _localMuted = true;
  bool _handRaised = false;
  VoiceRole _localRole = VoiceRole.listener;
  Timer? _vadPulseTimer;

  String? get activeRoomId => _activeRoomId;
  String? get activeRoomTitle => _activeRoomTitle;
  bool get isInRoom => _activeRoomId != null;
  bool get localMuted => _localMuted;
  bool get handRaised => _handRaised;
  VoiceRole get localRole => _localRole;

  /// Mirrors this device's participant document so a host "Give Mic" updates
  /// the local role. Without this, the promoted student stays a listener and
  /// the mute button never attaches to the audio track.
  void applyRemoteSelf(VoiceParticipant me) {
    final muted = me.role == VoiceRole.listener ? true : me.isMuted;
    if (_localRole == me.role && _localMuted == muted && _handRaised == me.handRaised) {
      return;
    }
    final becameSpeaker =
        _localRole == VoiceRole.listener && me.role != VoiceRole.listener;
    _localRole = me.role;
    _localMuted = muted;
    _handRaised = me.handRaised;
    notifyListeners();
    if (becameSpeaker) {
      unawaited(rtc.ensureMicrophone(enabled: !muted));
    } else if (me.role != VoiceRole.listener) {
      rtc.setMicEnabled(!muted);
    }
  }

  String get _uid => _auth.currentUser?.uid ?? '';

  /// Streams all currently live Chai Table voice rooms.
  Stream<List<VoiceRoom>> watchLiveRooms() {
    return _db
        .collection('voice_rooms')
        .where('isLive', isEqualTo: true)
        .orderBy('createdAt', descending: true)
        .limit(30)
        .snapshots()
        .map((snap) => snap.docs.map(VoiceRoom.fromDoc).toList());
  }

  /// Streams a single voice room document.
  Stream<VoiceRoom?> watchRoom(String roomId) {
    return _db
        .collection('voice_rooms')
        .doc(roomId)
        .snapshots()
        .map((d) => d.exists ? VoiceRoom.fromDoc(d) : null);
  }

  /// Streams participants inside a Chai Table room, sorted with Host -> Speakers -> Listeners.
  Stream<List<VoiceParticipant>> watchParticipants(String roomId) {
    return _db
        .collection('voice_rooms')
        .doc(roomId)
        .collection('participants')
        .orderBy('joinedAt', descending: false)
        .snapshots()
        .map((snap) {
      final list = snap.docs.map(VoiceParticipant.fromDoc).toList();
      list.sort((a, b) {
        final order = {
          VoiceRole.host: 0,
          VoiceRole.speaker: 1,
          VoiceRole.listener: 2,
        };
        final cmp = (order[a.role] ?? 2).compareTo(order[b.role] ?? 2);
        if (cmp != 0) return cmp;
        return a.joinedAt.compareTo(b.joinedAt);
      });
      return list;
    });
  }

  /// Creates and joins a new Chai Table audio room as Host.
  Future<String> createRoom({
    required String title,
    required String vibeTag,
    required String hostName,
    String? ringCosmeticId,
  }) async {
    final clean = title.trim();
    if (clean.length < 3 || clean.length > 56) {
      throw ArgumentError('Table title must be 3 to 56 characters.');
    }
    if (_activeRoomId != null) {
      await leaveActiveRoom();
    }

    final roomRef = _db.collection('voice_rooms').doc();
    final batch = _db.batch();
    batch.set(roomRef, {
      'title': clean,
      'vibeTag': vibeTag,
      'hostUid': _uid,
      'hostName': hostName,
      'createdAt': FieldValue.serverTimestamp(),
      'speakerCount': 1,
      'listenerCount': 0,
      'maxSpeakers': defaultMaxSpeakers,
      'isLive': true,
      'isLocked': false,
    });
    batch.set(roomRef.collection('participants').doc(_uid), {
      'fakeName': hostName,
      'role': VoiceRole.host.name,
      'isMuted': false,
      'handRaised': false,
      'speakingLevel': 0.0,
      'joinedAt': FieldValue.serverTimestamp(),
      if (ringCosmeticId != null) 'ringCosmeticId': ringCosmeticId,
    });
    await batch.commit();

    _activeRoomId = roomRef.id;
    _activeRoomTitle = clean;
    _localRole = VoiceRole.host;
    _localMuted = false;
    _handRaised = false;
    notifyListeners();
    try {
      await rtc.startSession(roomId: roomRef.id, startWithMic: true);
    } catch (_) {}
    return roomRef.id;
  }

  /// Joins an existing Chai Table as a muted listener.
  Future<void> joinRoom({
    required VoiceRoom room,
    required String myFakeName,
    String? ringCosmeticId,
  }) async {
    if (_activeRoomId == room.id) return;
    if (_activeRoomId != null) {
      await leaveActiveRoom();
    }

    final roomRef = _db.collection('voice_rooms').doc(room.id);
    final partRef = roomRef.collection('participants').doc(_uid);

    await _db.runTransaction((tx) async {
      final snap = await tx.get(roomRef);
      if (!snap.exists || (snap.data()?['isLive'] as bool?) != true) {
        throw StateError('This Chai Table has already closed.');
      }
      tx.set(partRef, {
        'fakeName': myFakeName,
        'role': VoiceRole.listener.name,
        'isMuted': true,
        'handRaised': false,
        'speakingLevel': 0.0,
        'joinedAt': FieldValue.serverTimestamp(),
        if (ringCosmeticId != null) 'ringCosmeticId': ringCosmeticId,
      });
    });

    _activeRoomId = room.id;
    _activeRoomTitle = room.title;
    _localRole = VoiceRole.listener;
    _localMuted = true;
    _handRaised = false;
    notifyListeners();
    try {
      await rtc.startSession(roomId: room.id, startWithMic: false);
    } catch (_) {}
  }

  /// Toggles local microphone mute (only for host/speakers).
  Future<void> toggleMute() async {
    if (_activeRoomId == null || _localRole == VoiceRole.listener) return;
    _localMuted = !_localMuted;
    rtc.setMicEnabled(!_localMuted);
    notifyListeners();
    await _db
        .collection('voice_rooms')
        .doc(_activeRoomId)
        .collection('participants')
        .doc(_uid)
        .update({
      'isMuted': _localMuted,
      'speakingLevel': _localMuted ? 0.0 : 0.35,
    });
  }

  /// Publishes real-time voice activity level (0.0-1.0) from audio engine.
  Future<void> publishSpeakingLevel(double level) async {
    if (_activeRoomId == null || _localMuted) return;
    final clamped = level.clamp(0.0, 1.0);
    await _db
        .collection('voice_rooms')
        .doc(_activeRoomId)
        .collection('participants')
        .doc(_uid)
        .update({'speakingLevel': clamped});
  }

  /// Raises or lowers the listener's hand to request a speaker mic.
  Future<void> toggleRaiseHand() async {
    if (_activeRoomId == null || _localRole != VoiceRole.listener) return;
    _handRaised = !_handRaised;
    notifyListeners();
    await _db
        .collection('voice_rooms')
        .doc(_activeRoomId)
        .collection('participants')
        .doc(_uid)
        .update({'handRaised': _handRaised});
  }

  /// Host-only: promotes a listener with raised hand to Speaker (enforcing maxSpeakers).
  Future<void> promoteToSpeaker({
    required String roomId,
    required String targetUid,
  }) async {
    final roomRef = _db.collection('voice_rooms').doc(roomId);
    final partRef = roomRef.collection('participants').doc(targetUid);
    await _db.runTransaction((tx) async {
      final roomSnap = await tx.get(roomRef);
      final data = roomSnap.data() ?? const {};
      final speakers = (data['speakerCount'] as num?)?.toInt() ?? 0;
      final maxSpeakers =
          (data['maxSpeakers'] as num?)?.toInt() ?? defaultMaxSpeakers;
      if (speakers >= maxSpeakers) {
        throw StateError('All $maxSpeakers speaker seats are currently full.');
      }
      tx.update(partRef, {
        'role': VoiceRole.speaker.name,
        'handRaised': false,
        'isMuted': false,
      });
      // speakerCount/listenerCount updated server-side by syncVoiceRoomCounts
    });
  }

  /// Host-only: moves a speaker back to Listener.
  Future<void> demoteToListener({
    required String roomId,
    required String targetUid,
  }) async {
    final roomRef = _db.collection('voice_rooms').doc(roomId);
    final partRef = roomRef.collection('participants').doc(targetUid);
    await _db.runTransaction((tx) async {
      tx.update(partRef, {
        'role': VoiceRole.listener.name,
        'isMuted': true,
        'speakingLevel': 0.0,
        'handRaised': false,
      });
      // speakerCount/listenerCount updated server-side by syncVoiceRoomCounts
    });
  }

  /// Relays a WebRTC SDP offer/answer or ICE candidate to a peer inside the room.
  Future<void> sendWebRtcSignal({
    required String roomId,
    required String targetUid,
    required String type,
    required Map<String, dynamic> payload,
  }) async {
    await _db.collection('voice_rooms').doc(roomId).collection('signals').add({
      'fromUid': _uid,
      'toUid': targetUid,
      'type': type,
      'payload': payload,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Leaves the active room and closes it automatically if empty or if Host ends it.
  Future<void> leaveActiveRoom({bool closeIfHost = false}) async {
    final roomId = _activeRoomId;
    if (roomId == null) return;
    _vadPulseTimer?.cancel();
    await rtc.stopSession();
    final wasHost = _localRole == VoiceRole.host;
    final wasSpeaker = _localRole != VoiceRole.listener;

    _activeRoomId = null;
    _activeRoomTitle = null;
    _localRole = VoiceRole.listener;
    _localMuted = true;
    _handRaised = false;
    notifyListeners();

    final roomRef = _db.collection('voice_rooms').doc(roomId);
    final partRef = roomRef.collection('participants').doc(_uid);

    await _db.runTransaction((tx) async {
      final snap = await tx.get(roomRef);
      if (!snap.exists) return;
      final d = snap.data() ?? const {};
      final sp = (d['speakerCount'] as num?)?.toInt() ?? 0;
      final ls = (d['listenerCount'] as num?)?.toInt() ?? 0;
      final nextSp = (sp - (wasSpeaker ? 1 : 0)).clamp(0, 999);
      final nextLs = (ls - (wasSpeaker ? 0 : 1)).clamp(0, 999);
      tx.delete(partRef);
      final shouldClose =
          (wasHost && closeIfHost) || (nextSp + nextLs <= 0);
      if (shouldClose) {
        tx.update(roomRef, {'isLive': false});
      }
    });
  }

  @override
  void dispose() {
    _vadPulseTimer?.cancel();
    rtc.dispose();
    super.dispose();
  }
}
