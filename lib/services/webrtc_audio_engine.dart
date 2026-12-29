import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v6.0 — Track 3a: Live WebRTC Mesh Audio Transport for Chai Table
/// Wires real `flutter_webrtc` RTCPeerConnections with acoustic echo
/// cancellation, noise suppression, and auto-gain control directly onto the
/// Firestore `voice_rooms/{roomId}/signals` relay.
/// ----------------------------------------------------------------------------
class WebRtcAudioEngine extends ChangeNotifier {
  WebRtcAudioEngine({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  bool _disposed = false;

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  static const String _turnUrl = String.fromEnvironment('TURN_URL');
  static const String _turnUser = String.fromEnvironment('TURN_USER');
  static const String _turnCred = String.fromEnvironment('TURN_CRED');

  static Map<String, dynamic> get _iceConfig => {
        'iceServers': [
          {'urls': 'stun:stun.l.google.com:19302'},
          {'urls': 'stun:stun1.l.google.com:19302'},
          if (_turnUrl.isNotEmpty)
            {
              'urls': _turnUrl,
              'username': _turnUser,
              'credential': _turnCred,
            },
        ],
      };

  final String _connectionQuality = 'good';
  String get connectionQuality => _connectionQuality;

  MediaStream? _localStream;
  final Map<String, RTCPeerConnection> _peers = {};
  final Map<String, MediaStream> _remoteStreams = {};
  final Map<String, List<RTCIceCandidate>> _pendingIce = {};
  final Set<String> _remoteDescReady = {};
  final Set<String> _makingOffer = {};
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _signalSub;
  String? _roomId;
  bool _micEnabled = false;

  bool get isConnected => _roomId != null;
  String? get roomId => _roomId;
  bool get micEnabled => _micEnabled;
  bool get hasLocalAudio => _localStream != null;
  int get connectedPeerCount => _peers.length;

  String get _uid => _auth.currentUser?.uid ?? '';

  /// Acquires local microphone with voice-optimized DSP constraints.
  Future<void> startSession({
    required String roomId,
    required bool startWithMic,
  }) async {
    await stopSession();
    _roomId = roomId;

    if (startWithMic) {
      try {
        _localStream = await navigator.mediaDevices.getUserMedia({
          'audio': {
            'echoCancellation': true,
            'noiseSuppression': true,
            'autoGainControl': true,
          },
          'video': false,
        });
        _micEnabled = true;
      } catch (_) {
        _micEnabled = false;
      }
    }

    _signalSub = _db
        .collection('voice_rooms')
        .doc(roomId)
        .collection('signals')
        .where('toUid', isEqualTo: _uid)
        .snapshots()
        .listen(_handleIncomingSignals);
    _emit();
  }

  /// Toggles microphone audio track mute without tearing down peer connections.
  void setMicEnabled(bool enabled) {
    _micEnabled = enabled;
    final tracks = _localStream?.getAudioTracks() ?? const [];
    for (final t in tracks) {
      t.enabled = enabled;
    }
    _emit();
  }

  /// Smaller uid places the first offer. The larger uid only answers, so two
  /// clients joining together cannot glare.
  Future<void> connectToPeer(String remoteUid) async {
    if (_roomId == null || remoteUid.isEmpty || remoteUid == _uid) return;
    if (_peers.containsKey(remoteUid)) return;
    if (_uid.compareTo(remoteUid) > 0) return;
    await _sendOffer(remoteUid);
  }

  /// Opens the mic if this device does not have one yet (listener promoted to
  /// speaker) and renegotiates so the new track is in the SDP.
  Future<void> ensureMicrophone({required bool enabled}) async {
    if (_roomId == null) return;
    var added = false;
    if (_localStream == null) {
      try {
        _localStream = await navigator.mediaDevices.getUserMedia({
          'audio': {
            'echoCancellation': true,
            'noiseSuppression': true,
            'autoGainControl': true,
          },
          'video': false,
        });
        added = true;
        for (final entry in _peers.entries) {
          for (final track in _localStream!.getAudioTracks()) {
            await entry.value.addTrack(track, _localStream!);
          }
        }
      } catch (_) {
        _emit();
        return;
      }
    }
    for (final track in _localStream!.getAudioTracks()) {
      track.enabled = enabled;
    }
    _micEnabled = enabled;
    if (added) {
      for (final id in _peers.keys.toList()) {
        await _sendOffer(id);
      }
    }
    _emit();
  }

  void dropPeersExcept(Set<String> liveUids) {
    final stale = _peers.keys.where((id) => !liveUids.contains(id)).toList();
    for (final id in stale) {
      _closePeer(id);
    }
  }

  Future<void> _sendOffer(String remoteUid) async {
    if (_roomId == null || _makingOffer.contains(remoteUid)) return;
    _makingOffer.add(remoteUid);
    try {
      final pc = _peers[remoteUid] ?? await _createPeerConnection(remoteUid);
      final offer = await pc.createOffer({'offerToReceiveAudio': 1});
      await pc.setLocalDescription(offer);
      await _emitSignal(remoteUid, 'offer', {
        'sdp': offer.sdp,
        'type': offer.type,
      });
    } catch (_) {
      await _closePeer(remoteUid);
    } finally {
      _makingOffer.remove(remoteUid);
    }
  }

  Future<RTCPeerConnection> _createPeerConnection(String remoteUid) async {
    final pc = await createPeerConnection(_iceConfig);
    _peers[remoteUid] = pc;

    final local = _localStream;
    if (local != null) {
      for (final track in local.getAudioTracks()) {
        await pc.addTrack(track, local);
      }
    }

    pc.onIceCandidate = (RTCIceCandidate candidate) {
      if (candidate.candidate == null) return;
      _emitSignal(remoteUid, 'ice', {
        'candidate': candidate.candidate,
        'sdpMid': candidate.sdpMid,
        'sdpMLineIndex': candidate.sdpMLineIndex,
      });
    };

    pc.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty) {
        _remoteStreams[remoteUid] = event.streams.first;
        _emit();
      }
    };

    pc.onConnectionState = (RTCPeerConnectionState state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        _closePeer(remoteUid);
      }
    };

    return pc;
  }

  Future<void> _handleIncomingSignals(
    QuerySnapshot<Map<String, dynamic>> snap,
  ) async {
    for (final change in snap.docChanges) {
      if (change.type != DocumentChangeType.added) continue;
      final data = change.doc.data();
      if (data == null) continue;
      final fromUid = (data['fromUid'] as String?) ?? '';
      final type = (data['type'] as String?) ?? '';
      final payload =
          Map<String, dynamic>.from((data['payload'] as Map?) ?? const {});
      if (fromUid.isEmpty) continue;

      try {
        if (type == 'offer') {
          final polite = _uid.compareTo(fromUid) > 0;
          var pc = _peers[fromUid];
          final glare = pc != null && _makingOffer.contains(fromUid);
          if (glare && !polite) {
            // Impolite peer keeps the offer it already sent.
          } else {
            if (glare && polite) {
              try {
                await pc.setLocalDescription(RTCSessionDescription('', 'rollback'));
              } catch (_) {
                await _closePeer(fromUid);
                pc = null;
              }
            }
            pc ??= await _createPeerConnection(fromUid);
            await pc.setRemoteDescription(
              RTCSessionDescription(
                payload['sdp'] as String?,
                payload['type'] as String?,
              ),
            );
            _remoteDescReady.add(fromUid);
            await _flushPendingIce(fromUid, pc);
            final answer = await pc.createAnswer({'offerToReceiveAudio': 1});
            await pc.setLocalDescription(answer);
            await _emitSignal(fromUid, 'answer', {
              'sdp': answer.sdp,
              'type': answer.type,
            });
          }
        } else if (type == 'answer') {
          final pc = _peers[fromUid];
          if (pc != null) {
            await pc.setRemoteDescription(
              RTCSessionDescription(
                payload['sdp'] as String?,
                payload['type'] as String?,
              ),
            );
            _remoteDescReady.add(fromUid);
            await _flushPendingIce(fromUid, pc);
          }
        } else if (type == 'ice') {
          final cand = RTCIceCandidate(
            payload['candidate'] as String?,
            payload['sdpMid'] as String?,
            (payload['sdpMLineIndex'] as num?)?.toInt(),
          );
          final pc = _peers[fromUid];
          if (pc != null && _remoteDescReady.contains(fromUid)) {
            await pc.addCandidate(cand);
          } else {
            _pendingIce.putIfAbsent(fromUid, () => <RTCIceCandidate>[]).add(cand);
          }
        }
      } catch (_) {
        // Ignore stale or out-of-order signaling frames cleanly.
      } finally {
        await change.doc.reference.delete().catchError((_) {});
      }
    }
  }

  Future<void> _emitSignal(
    String toUid,
    String type,
    Map<String, dynamic> payload,
  ) async {
    final rid = _roomId;
    if (rid == null || _uid.isEmpty) return;
    await _db.collection('voice_rooms').doc(rid).collection('signals').add({
      'fromUid': _uid,
      'toUid': toUid,
      'type': type,
      'payload': payload,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _flushPendingIce(String remoteUid, RTCPeerConnection pc) async {
    final queued = _pendingIce.remove(remoteUid);
    if (queued == null) return;
    for (final c in queued) {
      await pc.addCandidate(c);
    }
  }

  Future<void> _closePeer(String remoteUid) async {
    _pendingIce.remove(remoteUid);
    _remoteDescReady.remove(remoteUid);
    final pc = _peers.remove(remoteUid);
    _remoteStreams.remove(remoteUid);
    await pc?.close();
    _emit();
  }

  Future<void> stopSession() async {
    await _signalSub?.cancel();
    _signalSub = null;
    for (final pc in _peers.values) {
      await pc.close();
    }
    _peers.clear();
    _remoteStreams.clear();
    _pendingIce.clear();
    _remoteDescReady.clear();
    _makingOffer.clear();
    await _localStream?.dispose();
    _localStream = null;
    _roomId = null;
    _micEnabled = false;
    _emit();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(stopSession());
    super.dispose();
  }
}
