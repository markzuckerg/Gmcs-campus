import 'dart:math';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

/// Frosted glass container with subtle 1px inner border highlight.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 999,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    this.borderColor,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsets padding;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: C.surfaceElevated.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(
              color: borderColor ?? C.fg.withValues(alpha: 0.14),
              width: 1,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Subtle spring-curved entrance animation for newly appearing chat bubbles.
class SpringBubbleEntrance extends StatefulWidget {
  const SpringBubbleEntrance({super.key, required this.child});
  final Widget child;

  @override
  State<SpringBubbleEntrance> createState() => _SpringBubbleEntranceState();
}

class _SpringBubbleEntranceState extends State<SpringBubbleEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  )..forward();

  late final Animation<double> _scale = Tween<double>(begin: 0.94, end: 1.0)
      .animate(CurvedAnimation(parent: _ctl, curve: Curves.easeOutBack));
  late final Animation<double> _fade =
      CurvedAnimation(parent: _ctl, curve: Curves.easeOut);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}

/// Floating emoji burst particles when double-tapping a message or confession.
void showEmojiBurst(BuildContext context, {String emoji = '🔥'}) {
  final overlay = Overlay.of(context);
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => _EmojiBurstWidget(
      emoji: emoji,
      onDone: () => entry.remove(),
    ),
  );
  overlay.insert(entry);
}

class _EmojiBurstWidget extends StatefulWidget {
  const _EmojiBurstWidget({required this.emoji, required this.onDone});
  final String emoji;
  final VoidCallback onDone;

  @override
  State<_EmojiBurstWidget> createState() => _EmojiBurstWidgetState();
}

class _EmojiBurstWidgetState extends State<_EmojiBurstWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  final List<_Particle> _particles = List.generate(7, (i) {
    final rng = Random(i * 31 + DateTime.now().millisecond);
    return _Particle(
      dx: (rng.nextDouble() - 0.5) * 140,
      dy: -90 - rng.nextDouble() * 110,
      size: 20 + rng.nextDouble() * 12,
    );
  });

  @override
  void initState() {
    super.initState();
    _ctl.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctl,
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(_ctl.value);
          final opacity = (1.0 - _ctl.value).clamp(0.0, 1.0);
          return Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final p in _particles)
                  Transform.translate(
                    offset: Offset(p.dx * t, p.dy * t),
                    child: Opacity(
                      opacity: opacity,
                      child: Text(
                        widget.emoji,
                        style: TextStyle(fontSize: p.size),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Particle {
  const _Particle({required this.dx, required this.dy, required this.size});
  final double dx;
  final double dy;
  final double size;
}
