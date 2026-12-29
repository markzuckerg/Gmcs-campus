import 'dart:async';
import 'dart:ui';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../core/utils.dart';
import '../models/models.dart';

class DeliveryStatusTick extends StatelessWidget {
  const DeliveryStatusTick({
    super.key,
    required this.state,
    required this.mine,
    this.onRetry,
  });

  final DeliveryState state;
  final bool mine;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (!mine) return const SizedBox.shrink();
    switch (state) {
      case DeliveryState.sending:
        return Icon(
          Icons.schedule_rounded,
          size: 12,
          color: C.brassInk.withValues(alpha: 0.65),
        );
      case DeliveryState.sent:
        return Icon(
          Icons.done_all_rounded,
          size: 13,
          color: C.brassInk.withValues(alpha: 0.72),
        );
      case DeliveryState.failed:
        return GestureDetector(
          onTap: onRetry,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, size: 13, color: C.danger),
              const SizedBox(width: 2),
              Text(
                'Retry',
                style: body(10.5, color: C.danger, weight: FontWeight.w700),
              ),
            ],
          ),
        );
    }
  }
}

class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, required this.isOffline});
  final bool isOffline;

  @override
  Widget build(BuildContext context) {
    if (!isOffline) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      color: C.danger.withValues(alpha: 0.18),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.wifi_off_rounded, size: 15, color: C.danger),
          const SizedBox(width: 8),
          Text(
            'Offline — showing cached data & queuing messages',
            style: body(12.5, color: C.danger, weight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

/// Renders either a normal campus photo (with Hero zoom transition) or a View-Once blur-to-reveal photo.
class BlurToRevealMedia extends StatelessWidget {
  const BlurToRevealMedia({
    super.key,
    required this.url,
    required this.viewOnce,
    required this.alreadyViewed,
    required this.mine,
    required this.onMarkViewed,
  });

  final String url;
  final bool viewOnce;
  final bool alreadyViewed;
  final bool mine;
  final VoidCallback onMarkViewed;

  void _openViewer(BuildContext context) {
    unawaited(HapticFeedback.lightImpact());
    if (viewOnce && !mine && !alreadyViewed) {
      onMarkViewed();
    }
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black.withValues(alpha: 0.92),
        pageBuilder: (ctx, _, __) => GestureDetector(
          onTap: () => Navigator.of(ctx).pop(),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              child: Stack(
                children: [
                  Center(
                    child: Hero(
                      tag: 'media_$url',
                      child: InteractiveViewer(
                        child: Image.network(url, fit: BoxFit.contain),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ),
                  if (viewOnce)
                    Positioned(
                      bottom: 20,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'View-once photo · Tap anywhere to close',
                            style: body(12.5, color: C.brass),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (viewOnce && alreadyViewed && !mine) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: C.surface2,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.visibility_off_rounded, size: 16, color: C.muted),
            const SizedBox(width: 8),
            Text('View-once photo opened', style: body(13, color: C.muted)),
          ],
        ),
      );
    }

    if (viewOnce) {
      return GestureDetector(
        onTap: () => _openViewer(context),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 210,
            height: 150,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Image.network(url, fit: BoxFit.cover),
                ),
                Container(color: Colors.black.withValues(alpha: 0.35)),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: C.surface.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: C.brass),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.filter_1_rounded, size: 16, color: C.brass),
                        const SizedBox(width: 6),
                        Text(
                          'Tap to view once',
                          style: body(
                            12.5,
                            color: C.brass,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: () => _openViewer(context),
      child: Hero(
        tag: 'media_$url',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 230, maxHeight: 240),
            child: Image.network(
              url,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return Container(
                  width: 200,
                  height: 140,
                  color: C.surface2,
                  alignment: Alignment.center,
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: C.brass,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class VoiceNoteBubble extends StatefulWidget {
  const VoiceNoteBubble({
    super.key,
    required this.url,
    required this.durationMs,
    required this.mine,
  });

  final String url;
  final int durationMs;
  final bool mine;

  @override
  State<VoiceNoteBubble> createState() => _VoiceNoteBubbleState();
}

class _VoiceNoteBubbleState extends State<VoiceNoteBubble> {
  final AudioPlayer _player = AudioPlayer();
  bool _playing = false;
  double _progress = 0.0;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;

  static const List<double> _bars = [
    0.35, 0.7, 0.5, 0.9, 0.6, 0.4, 0.85, 1.0, 0.65, 0.45, 0.8, 0.55, 0.35, 0.7,
  ];

  @override
  void initState() {
    super.initState();
    _stateSub = _player.onPlayerStateChanged.listen((s) {
      if (!mounted) return;
      setState(() {
        _playing = s == PlayerState.playing;
        if (s == PlayerState.completed) _progress = 0.0;
      });
    });
    _posSub = _player.onPositionChanged.listen((pos) {
      if (!mounted || widget.durationMs <= 0) return;
      setState(() {
        _progress = (pos.inMilliseconds / widget.durationMs).clamp(0.0, 1.0);
      });
    });
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _posSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    unawaited(HapticFeedback.selectionClick());
    if (_playing) {
      await _player.pause();
    } else {
      await _player.play(UrlSource(widget.url));
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeColor = widget.mine ? C.brassInk : C.brass;
    final idleColor = widget.mine
        ? C.brassInk.withValues(alpha: 0.32)
        : C.muted.withValues(alpha: 0.35);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: _toggle,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: widget.mine ? C.brassInk : C.brass,
              shape: BoxShape.circle,
            ),
            child: Icon(
              _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: 20,
              color: widget.mine ? C.brass : C.brassInk,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Row(
          children: List.generate(_bars.length, (i) {
            final filled = (i / _bars.length) <= _progress;
            return Container(
              width: 3,
              height: 22 * _bars[i],
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(
                color: filled ? activeColor : idleColor,
                borderRadius: BorderRadius.circular(99),
              ),
            );
          }),
        ),
        const SizedBox(width: 10),
        Text(
          formatDurationMs(widget.durationMs),
          style: body(
            11.5,
            color: widget.mine ? C.brassInk : C.muted,
            weight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
