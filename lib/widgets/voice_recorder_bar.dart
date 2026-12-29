import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../core/utils.dart';

/// WhatsApp-grade Hold-to-Record voice button:
/// - Long-press to start recording.
/// - Slide left (> 90px) to cancel with haptic thud.
/// - Slide up (> 70px) to lock hands-free recording.
class VoiceHoldButton extends StatefulWidget {
  const VoiceHoldButton({
    super.key,
    required this.onStartRecord,
    required this.onStopAndSend,
    required this.onCancelRecord,
  });

  final Future<void> Function() onStartRecord;
  final Future<void> Function() onStopAndSend;
  final Future<void> Function() onCancelRecord;

  @override
  State<VoiceHoldButton> createState() => _VoiceHoldButtonState();
}

class _VoiceHoldButtonState extends State<VoiceHoldButton> {
  bool _recording = false;
  bool _locked = false;
  double _dragX = 0;
  double _dragY = 0;
  int _elapsedMs = 0;
  Timer? _clock;

  void _startTimer() {
    _clock?.cancel();
    _elapsedMs = 0;
    _clock = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (mounted) setState(() => _elapsedMs += 200);
    });
  }

  void _stopTimer() {
    _clock?.cancel();
    _clock = null;
  }

  Future<void> _onLongPressStart(LongPressStartDetails _) async {
    unawaited(HapticFeedback.mediumImpact());
    await widget.onStartRecord();
    if (!mounted) return;
    setState(() {
      _recording = true;
      _locked = false;
      _dragX = 0;
      _dragY = 0;
    });
    _startTimer();
  }

  void _onLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    if (!_recording || _locked) return;
    final dx = details.offsetFromOrigin.dx;
    final dy = details.offsetFromOrigin.dy;
    setState(() {
      _dragX = dx.clamp(-120.0, 0.0);
      _dragY = dy.clamp(-90.0, 0.0);
    });

    if (dx <= -95) {
      unawaited(HapticFeedback.heavyImpact());
      _cancel();
    } else if (dy <= -70) {
      unawaited(HapticFeedback.lightImpact());
      setState(() => _locked = true);
    }
  }

  Future<void> _onLongPressEnd(LongPressEndDetails _) async {
    if (!_recording || _locked) return;
    await _finish();
  }

  Future<void> _finish() async {
    _stopTimer();
    setState(() {
      _recording = false;
      _locked = false;
      _dragX = 0;
      _dragY = 0;
    });
    await widget.onStopAndSend();
  }

  Future<void> _cancel() async {
    _stopTimer();
    setState(() {
      _recording = false;
      _locked = false;
      _dragX = 0;
      _dragY = 0;
    });
    await widget.onCancelRecord();
  }

  @override
  void dispose() {
    _stopTimer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_locked) {
      return Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: C.danger.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: C.danger),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(Icons.delete_outline_rounded, color: C.danger, size: 20),
              visualDensity: VisualDensity.compact,
              onPressed: _cancel,
            ),
            Text(
              formatDurationMs(_elapsedMs),
              style: body(13, color: C.fg, weight: FontWeight.w600),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: _finish,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: C.brass,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Send',
                  style: body(12.5, color: C.brassInk, weight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return GestureDetector(
      onLongPressStart: _onLongPressStart,
      onLongPressMoveUpdate: _onLongPressMoveUpdate,
      onLongPressEnd: _onLongPressEnd,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_recording)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                _dragX < -45
                    ? '🗑️ Release to cancel'
                    : '← Slide cancel · ↑ Lock · ${formatDurationMs(_elapsedMs)}',
                style: body(
                  12,
                  color: _dragX < -45 ? C.danger : C.brass,
                  weight: FontWeight.w500,
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(_dragX * 0.25, _dragY * 0.25),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: _recording ? C.danger : C.surface2,
                shape: BoxShape.circle,
                border: Border.all(
                  color: _recording ? C.danger : C.line,
                ),
              ),
              child: Icon(
                Icons.mic_rounded,
                color: _recording ? Colors.white : C.brass,
                size: 22,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
