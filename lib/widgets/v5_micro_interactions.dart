import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../services/karma_cosmetics_service.dart';
import '../services/voice_room_service.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Flagship Micro-Interaction Widgets
/// 1. AnimatedKarmaRingAvatar — pulsing cosmetic ring unlocked via Karma
/// 2. ChaiTableMiniDock — persistent live-audio dock across all screens
/// 3. ResumableUploadPill — live Hostel-Wi-Fi compression & upload indicator
/// ----------------------------------------------------------------------------

class AnimatedKarmaRingAvatar extends StatefulWidget {
  const AnimatedKarmaRingAvatar({
    super.key,
    required this.initial,
    this.ringCosmeticId,
    this.radius = 24,
    this.isSpeaking = false,
  });

  final String initial;
  final String? ringCosmeticId;
  final double radius;
  final bool isSpeaking;

  @override
  State<AnimatedKarmaRingAvatar> createState() =>
      _AnimatedKarmaRingAvatarState();
}

class _AnimatedKarmaRingAvatarState extends State<AnimatedKarmaRingAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cosmeticColor =
        KarmaCosmeticsService.ringColorForId(widget.ringCosmeticId);
    final ringColor =
        widget.isSpeaking ? C.online : (cosmeticColor ?? C.line);

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final glow = widget.isSpeaking || cosmeticColor != null
            ? 0.25 + _ctrl.value * 0.45
            : 0.0;
        return Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: ringColor,
              width: widget.isSpeaking ? 2.8 : 1.8,
            ),
            boxShadow: glow > 0
                ? [
                    BoxShadow(
                      color: ringColor.withValues(alpha: glow),
                      blurRadius: 12,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
          child: CircleAvatar(
            radius: widget.radius,
            backgroundColor: C.surface2,
            child: Text(
              widget.initial.isEmpty ? '?' : widget.initial[0].toUpperCase(),
              style: display(widget.radius * 0.85, color: C.brass),
            ),
          ),
        );
      },
    );
  }
}

/// Persistent floating live-audio bar shown while the student is inside a Chai Table.
class ChaiTableMiniDock extends StatelessWidget {
  const ChaiTableMiniDock({
    super.key,
    required this.voiceService,
    required this.onExpand,
  });

  final VoiceRoomService voiceService;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: voiceService,
      builder: (context, _) {
        if (!voiceService.isInRoom) return const SizedBox.shrink();
        return SafeArea(
          top: false,
          child: GestureDetector(
            onTap: onExpand,
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: C.surfaceElevated,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: C.online, width: 1.4),
              ),
              child: Row(
                children: [
                  Icon(Icons.graphic_eq_rounded, color: C.online, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          voiceService.activeRoomTitle ?? 'Chai Table Live',
                          style: body(14, color: C.fg),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Tap to return to live audio stage',
                          style: body(11, color: C.online),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      voiceService.localMuted ? Icons.mic_off : Icons.mic,
                      color: voiceService.localMuted ? C.muted : C.online,
                      size: 20,
                    ),
                    onPressed: voiceService.toggleMute,
                  ),
                  IconButton(
                    icon: Icon(Icons.call_end_rounded,
                        color: C.danger, size: 20,),
                    onPressed: voiceService.leaveActiveRoom,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Compact upload progress & WebP bandwidth-savings chip for Hostel Wi-Fi mode.
class ResumableUploadPill extends StatelessWidget {
  const ResumableUploadPill({
    super.key,
    required this.progress,
    required this.savingsPercent,
  });

  final double progress;
  final double savingsPercent;

  @override
  Widget build(BuildContext context) {
    final pct = (progress.clamp(0.0, 1.0) * 100).round();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: C.surfaceElevated,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: C.brass.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              value: progress > 0 ? progress : null,
              strokeWidth: 2,
              color: C.brass,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'Uploading $pct% • Saved ${savingsPercent.round()}% data',
            style: body(12, color: C.fg),
          ),
        ],
      ),
    );
  }
}
