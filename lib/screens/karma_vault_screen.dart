import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../models/v5_models.dart';
import '../services/karma_cosmetics_service.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Campus Karma & Unlockable Cosmetics Vault Screen
/// ----------------------------------------------------------------------------
class KarmaVaultScreen extends StatelessWidget {
  const KarmaVaultScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final service = KarmaCosmeticsService();

    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        backgroundColor: C.bg,
        elevation: 0,
        title: Text('Karma & Vault', style: display(24)),
      ),
      body: StreamBuilder<KarmaProfile>(
        stream: service.watchMyKarma(),
        builder: (context, snap) {
          final profile = snap.data ?? KarmaProfile.empty('');
          final tier = profile.tier;
          final next = tier.nextTier;

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: C.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: C.brass, width: 1.4),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: C.brassSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            tier.label.toUpperCase(),
                            style: body(11, color: C.brass),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${profile.points} Karma',
                          style: display(24, color: C.brass),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(tier.subtitle, style: body(14, color: C.muted)),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: profile.progressToNext,
                        minHeight: 8,
                        backgroundColor: C.surface2,
                        valueColor: AlwaysStoppedAnimation<Color>(C.brass),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      next == null
                          ? 'Maximum campus tier reached!'
                          : '${next.minPoints - profile.points} Karma to ${next.label}',
                      style: body(12, color: C.muted),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _StatPill(
                          label: 'Relates',
                          value: '${profile.confessionRelates}',
                        ),
                        _StatPill(
                          label: 'Replies',
                          value: '${profile.helpfulReplies}',
                        ),
                        _StatPill(
                          label: 'AMAs',
                          value: '${profile.amasHosted}',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text('UNLOCKABLE COSMETICS', style: body(12, color: C.brass)),
              const SizedBox(height: 12),
              ...KarmaCosmeticsService.catalog.map((item) {
                final unlocked = profile.canAfford(item);
                final equipped = profile.equippedRingId == item.id ||
                    profile.equippedReactionPackId == item.id ||
                    profile.equippedThemeId == item.id;
                final swatch = Color(item.previewHex);
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: C.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: equipped ? swatch : C.line,
                      width: equipped ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: swatch.withValues(alpha: 0.18),
                          border: Border.all(color: swatch, width: 2.5),
                        ),
                        child: Icon(
                          item.kind == CosmeticKind.avatarRing
                              ? Icons.blur_circular
                              : (item.kind == CosmeticKind.bonusTheme
                                  ? Icons.palette_outlined
                                  : Icons.auto_awesome),
                          color: swatch,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.name, style: display(18)),
                            const SizedBox(height: 2),
                            Text(
                              item.description,
                              style: body(12, color: C.muted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (equipped)
                        Text('Equipped', style: body(12, color: C.online))
                      else if (unlocked)
                        TextButton(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            service.equipCosmetic(profile: profile, item: item);
                          },
                          child: Text('Equip', style: body(13, color: C.brass)),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: C.surface2,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${item.requiredKarma} KP',
                            style: body(11, color: C.muted),
                          ),
                        ),
                    ],
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: C.surface2,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(value, style: display(18, color: C.fg)),
          Text(label, style: body(11, color: C.muted)),
        ],
      ),
    );
  }
}
