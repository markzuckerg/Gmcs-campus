import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
/// Session startup announcement. Playback starts only from the help-screen Next tap.
class CampusIntroAudio extends ChangeNotifier {
  CampusIntroAudio._();

  static final CampusIntroAudio instance = CampusIntroAudio._();

  static const String assetPath = 'audio/gmcs-bigboss-intro.mp3';

  AudioPlayer? _player;
  StreamSubscription<void>? _completeSub;
  bool _started = false;
  bool _muted = false;
  bool _finished = false;

  bool get muted => _muted;
  bool get showToggle => _started && !_finished;

  /// Starts the announcement once. Failures stay silent and never throw.
  Future<void> startFromGesture() async {
    if (_started || _muted || _finished) return;
    _started = true;
    notifyListeners();
    try {
      final player = _player ??= AudioPlayer();
      await _completeSub?.cancel();
      _completeSub = player.onPlayerComplete.listen((_) {
        _finished = true;
        notifyListeners();
      });
      await player.play(AssetSource(assetPath));
    } catch (_) {
      _finished = true;
      notifyListeners();
    }
  }

  /// Mutes or unmutes for the rest of this session.
  Future<void> toggleMute() async {
    if (!_started || _finished) return;
    _muted = !_muted;
    notifyListeners();
    try {
      if (_muted) {
        await _player?.pause();
      } else {
        await _player?.resume();
      }
    } catch (_) {}
  }

  /// Resets session audio state. Used by widget tests.
  Future<void> resetSession() async {
    _started = false;
    _muted = false;
    _finished = false;
    try {
      await _completeSub?.cancel();
      _completeSub = null;
      await _player?.stop();
    } catch (_) {}
    notifyListeners();
  }
}
