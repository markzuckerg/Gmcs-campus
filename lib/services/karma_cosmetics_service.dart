import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme_engine.dart';
import '../models/v5_models.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Campus Karma & Unlockable Cosmetics Service
/// Rewards positive campus engagement (confession relates, helpful thread
/// replies, AMA hosting, daily streaks) with unlockable animated avatar rings,
/// custom reaction packs, and bonus nocturnal palettes.
/// ----------------------------------------------------------------------------
class KarmaCosmeticsService {
  KarmaCosmeticsService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  String get _uid => _auth.currentUser?.uid ?? '';

  /// Full catalog of unlockable cosmetics earned strictly through Campus Karma.
  static const List<CosmeticItem> catalog = [
    CosmeticItem(
      id: 'ring_brass_halo',
      kind: CosmeticKind.avatarRing,
      name: 'Brass Halo Ring',
      description: 'Warm nocturnal brass glow around your Chai Table & profile avatar.',
      requiredKarma: 100,
      previewHex: 0xFFE5B45B,
    ),
    CosmeticItem(
      id: 'ring_emerald_pulse',
      kind: CosmeticKind.avatarRing,
      name: 'Emerald Pulse Ring',
      description: 'Animated neon-mint pulse for active Night Owls.',
      requiredKarma: 350,
      previewHex: 0xFF4BE3AC,
    ),
    CosmeticItem(
      id: 'ring_phantom_aurora',
      kind: CosmeticKind.avatarRing,
      name: 'Phantom Aurora Ring',
      description: 'Mythic violet-gold aura reserved for GMCS Phantoms.',
      requiredKarma: 1500,
      previewHex: 0xFFB88CFF,
    ),
    CosmeticItem(
      id: 'pack_med_school',
      kind: CosmeticKind.reactionPack,
      name: 'Med-School Reactions',
      description: 'Adds custom stethoscope, coffee-IV & viva-survivor reactions.',
      requiredKarma: 200,
      previewHex: 0xFF5BD486,
    ),
    CosmeticItem(
      id: 'theme_neon_hostel',
      kind: CosmeticKind.bonusTheme,
      name: 'Neon Hostel Palette',
      description: 'Deep indigo midnight surface with electric cyan highlights.',
      requiredKarma: 500,
      previewHex: 0xFF38BDF8,
    ),
    CosmeticItem(
      id: 'theme_royal_saffron',
      kind: CosmeticKind.bonusTheme,
      name: 'Royal Saffron Palette',
      description: 'Warm Kashmir saffron & charcoal editorial finish.',
      requiredKarma: 800,
      previewHex: 0xFFF59E0B,
    ),
  ];

  /// Karma point weights used across client previews and Cloud Function triggers.
  static const int pointsPerConfessionRelate = 5;
  static const int pointsPerHelpfulReply = 8;
  static const int pointsPerAmaHosted = 40;
  static const int pointsPerDailyStreakDay = 10;

  /// Pure deterministic calculator for testing & local optimistic previews.
  static int calculateTotalKarma({
    required int confessionRelates,
    required int helpfulReplies,
    required int amasHosted,
    required int streakDays,
  }) {
    return confessionRelates * pointsPerConfessionRelate +
        helpfulReplies * pointsPerHelpfulReply +
        amasHosted * pointsPerAmaHosted +
        streakDays * pointsPerDailyStreakDay;
  }

  /// Resolves an equipped avatar ring color for UI borders.
  static Color? ringColorForId(String? ringId) {
    if (ringId == null || ringId.isEmpty) return null;
    for (final item in catalog) {
      if (item.id == ringId && item.kind == CosmeticKind.avatarRing) {
        return Color(item.previewHex);
      }
    }
    return null;
  }

  /// Streams the current student's live KarmaProfile.
  Stream<KarmaProfile> watchMyKarma() {
    if (_uid.isEmpty) return Stream.value(KarmaProfile.empty(''));
    return _db
        .collection('karma_profiles')
        .doc(_uid)
        .snapshots()
        .map((doc) =>
            doc.exists ? KarmaProfile.fromDoc(doc) : KarmaProfile.empty(_uid),);
  }

  /// Equips an unlocked cosmetic item onto the student's profile.
  Future<void> equipCosmetic({
    required KarmaProfile profile,
    required CosmeticItem item,
  }) async {
    if (!profile.canAfford(item)) {
      throw StateError(
        'Requires ${item.requiredKarma} Karma (you have ${profile.points}).',
      );
    }
    if (!profile.unlockedIds.contains(item.id)) {
      await FirebaseFunctions.instanceFor(region: 'asia-south1')
          .httpsCallable('unlockKarmaCosmetic')
          .call<Map<String, dynamic>>({'cosmeticId': item.id});
    }
    final ref = _db.collection('karma_profiles').doc(_uid);
    final update = <String, dynamic>{};
    if (item.kind == CosmeticKind.avatarRing) {
      update['equippedRingId'] = item.id;
    } else if (item.kind == CosmeticKind.reactionPack) {
      update['equippedReactionPackId'] = item.id;
    } else if (item.kind == CosmeticKind.bonusTheme) {
      update['equippedThemeId'] = item.id;
      final themeId = item.id == 'theme_royal_saffron'
          ? CampusThemeId.velvetEspresso
          : CampusThemeId.obsidianMint;
      await ThemeEngine.instance.setTheme(themeId);
    }
    await ref.set(update, SetOptions(merge: true));
  }
}
