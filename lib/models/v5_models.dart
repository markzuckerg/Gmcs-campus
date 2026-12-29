import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Domain Models
/// Covers: Crush Radar, Anonymous Spot Check-Ins, 24h Pop-Up Rooms, Chai Table
/// Voice Rooms, DM Burn Timers & Screenshot Alerts, Message Threads, Campus
/// Stickers, Campus Karma & Unlockable Cosmetics, Privacy Lock, Media Blur-Up,
/// and Remote Config Kill-Switches.
/// ----------------------------------------------------------------------------

DateTime _parseTimestamp(dynamic raw, {DateTime? fallback}) {
  if (raw is Timestamp) return raw.toDate();
  if (raw is DateTime) return raw;
  if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
  if (raw is String) {
    final parsed = DateTime.tryParse(raw);
    if (parsed != null) return parsed;
  }
  return fallback ?? DateTime.now();
}

/// A private one-way crush commitment stored using a salted SHA-256 digest
/// so unrequited crushes cannot be enumerated or leaked from Firestore.
@immutable
class CrushEntry {
  const CrushEntry({
    required this.id,
    required this.ownerUid,
    required this.targetHash,
    required this.targetDisplayHint,
    required this.createdAt,
    required this.matched,
    this.matchId,
    this.matchedFakeName,
  });

  final String id;
  final String ownerUid;
  final String targetHash;
  final String targetDisplayHint;
  final DateTime createdAt;
  final bool matched;
  final String? matchId;
  final String? matchedFakeName;

  factory CrushEntry.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return CrushEntry(
      id: doc.id,
      ownerUid: (d['ownerUid'] as String?) ?? '',
      targetHash: (d['targetHash'] as String?) ?? '',
      targetDisplayHint: (d['targetDisplayHint'] as String?) ?? 'Secret',
      createdAt: _parseTimestamp(d['createdAt']),
      matched: (d['matched'] as bool?) ?? false,
      matchId: d['matchId'] as String?,
      matchedFakeName: d['matchedFakeName'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        'ownerUid': ownerUid,
        'targetHash': targetHash,
        'targetDisplayHint': targetDisplayHint,
        'createdAt': Timestamp.fromDate(createdAt),
        'matched': matched,
        if (matchId != null) 'matchId': matchId,
        if (matchedFakeName != null) 'matchedFakeName': matchedFakeName,
      };
}

/// Mutual match created server-side only when both students commit to each other.
@immutable
class CrushMatch {
  const CrushMatch({
    required this.id,
    required this.uids,
    required this.namesByUid,
    required this.dmThreadId,
    required this.matchedAt,
    required this.revealedByUids,
  });

  final String id;
  final List<String> uids;
  final Map<String, String> namesByUid;
  final String dmThreadId;
  final DateTime matchedAt;
  final List<String> revealedByUids;

  String partnerNameFor(String myUid) {
    for (final entry in namesByUid.entries) {
      if (entry.key != myUid) return entry.value;
    }
    return 'Campus Match';
  }

  String partnerUidFor(String myUid) {
    return uids.firstWhere((u) => u != myUid, orElse: () => '');
  }

  bool isSeenBy(String myUid) => revealedByUids.contains(myUid);

  factory CrushMatch.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final rawNames = (d['namesByUid'] as Map?) ?? const {};
    return CrushMatch(
      id: doc.id,
      uids: List<String>.from((d['uids'] as List?) ?? const []),
      namesByUid: rawNames.map((k, v) => MapEntry(k.toString(), v.toString())),
      dmThreadId: (d['dmThreadId'] as String?) ?? '',
      matchedAt: _parseTimestamp(d['matchedAt']),
      revealedByUids:
          List<String>.from((d['revealedByUids'] as List?) ?? const []),
    );
  }
}

/// Pre-defined real GMCS campus spots for zero-GPS anonymous vibe check-ins.
@immutable
class CampusSpot {
  const CampusSpot({
    required this.id,
    required this.name,
    required this.zone,
    required this.tagline,
    required this.accentHex,
    required this.iconCode,
  });

  final String id;
  final String name;
  final String zone;
  final String tagline;
  final int accentHex;
  final String iconCode;
}

/// Aggregated live pulse for a single campus spot.
@immutable
class SpotPulseSummary {
  const SpotPulseSummary({
    required this.spot,
    required this.activeCount,
    required this.topVibes,
    required this.myCheckedIn,
    this.myExpiresAt,
  });

  final CampusSpot spot;
  final int activeCount;
  final List<String> topVibes;
  final bool myCheckedIn;
  final DateTime? myExpiresAt;

  /// Normalized crowd heat ratio in [0.0, 1.0] for heatmap bar rendering.
  double heatRatio(int maxActive) {
    if (maxActive <= 0) return 0.0;
    return (activeCount / maxActive).clamp(0.0, 1.0);
  }
}

/// An individual 2-hour anonymous check-in record.
@immutable
class CampusSpotCheckin {
  const CampusSpotCheckin({
    required this.uid,
    required this.spotId,
    required this.vibe,
    required this.checkedInAt,
    required this.expiresAt,
  });

  final String uid;
  final String spotId;
  final String vibe;
  final DateTime checkedInAt;
  final DateTime expiresAt;

  bool get isExpired => DateTime.now().isAfter(expiresAt);

  Duration get remaining =>
      isExpired ? Duration.zero : expiresAt.difference(DateTime.now());

  factory CampusSpotCheckin.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? const <String, dynamic>{};
    return CampusSpotCheckin(
      uid: (d['uid'] as String?) ?? doc.id,
      spotId: (d['spotId'] as String?) ?? '',
      vibe: (d['vibe'] as String?) ?? '',
      checkedInAt: _parseTimestamp(d['checkedInAt']),
      expiresAt: _parseTimestamp(d['expiresAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'spotId': spotId,
        'vibe': vibe,
        'checkedInAt': Timestamp.fromDate(checkedInAt),
        'expiresAt': Timestamp.fromDate(expiresAt),
      };
}

/// Ephemeral 24-hour student-created Pop-Up Room.
@immutable
class PopupRoom {
  const PopupRoom({
    required this.id,
    required this.title,
    required this.topicTag,
    required this.description,
    required this.creatorUid,
    required this.creatorName,
    required this.createdAt,
    required this.expiresAt,
    required this.memberCount,
    required this.messageCount,
    required this.isPinnedByOwner,
    required this.archived,
  });

  final String id;
  final String title;
  final String topicTag;
  final String description;
  final String creatorUid;
  final String creatorName;
  final DateTime createdAt;
  final DateTime expiresAt;
  final int memberCount;
  final int messageCount;
  final bool isPinnedByOwner;
  final bool archived;

  bool get isExpired => archived || DateTime.now().isAfter(expiresAt);

  Duration get remaining =>
      isExpired ? Duration.zero : expiresAt.difference(DateTime.now());

  String get remainingLabel {
    final d = remaining;
    if (d == Duration.zero) return 'Ended';
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    if (h > 0) return '${h}h ${m}m left';
    return '${m}m left';
  }

  factory PopupRoom.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return PopupRoom(
      id: doc.id,
      title: (d['title'] as String?) ?? 'Untitled Room',
      topicTag: (d['topicTag'] as String?) ?? 'General',
      description: (d['description'] as String?) ?? '',
      creatorUid: (d['creatorUid'] as String?) ?? '',
      creatorName: (d['creatorName'] as String?) ?? 'Anonymous',
      createdAt: _parseTimestamp(d['createdAt']),
      expiresAt: _parseTimestamp(d['expiresAt']),
      memberCount: (d['memberCount'] as num?)?.toInt() ?? 1,
      messageCount: (d['messageCount'] as num?)?.toInt() ?? 0,
      isPinnedByOwner: (d['isPinnedByOwner'] as bool?) ?? false,
      archived: (d['archived'] as bool?) ?? false,
    );
  }
}

/// Message inside a 24h Pop-Up Room.
@immutable
class PopupRoomMessage {
  const PopupRoomMessage({
    required this.id,
    required this.uid,
    required this.senderName,
    required this.text,
    required this.createdAt,
    this.replyToId,
    this.replyToPreview,
    this.stickerId,
    this.karmaBadge,
  });

  final String id;
  final String uid;
  final String senderName;
  final String text;
  final DateTime createdAt;
  final String? replyToId;
  final String? replyToPreview;
  final String? stickerId;
  final String? karmaBadge;

  factory PopupRoomMessage.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return PopupRoomMessage(
      id: doc.id,
      uid: (d['uid'] as String?) ?? '',
      senderName: (d['senderName'] as String?) ?? 'Student',
      text: (d['text'] as String?) ?? '',
      createdAt: _parseTimestamp(d['createdAt']),
      replyToId: d['replyToId'] as String?,
      replyToPreview: d['replyToPreview'] as String?,
      stickerId: d['stickerId'] as String?,
      karmaBadge: d['karmaBadge'] as String?,
    );
  }
}

/// Role inside a Chai Table drop-in voice room.
enum VoiceRole { host, speaker, listener }

/// Ephemeral anonymous live audio room ("Chai Table").
@immutable
class VoiceRoom {
  const VoiceRoom({
    required this.id,
    required this.title,
    required this.vibeTag,
    required this.hostUid,
    required this.hostName,
    required this.createdAt,
    required this.speakerCount,
    required this.listenerCount,
    required this.maxSpeakers,
    required this.isLive,
    required this.isLocked,
  });

  final String id;
  final String title;
  final String vibeTag;
  final String hostUid;
  final String hostName;
  final DateTime createdAt;
  final int speakerCount;
  final int listenerCount;
  final int maxSpeakers;
  final bool isLive;
  final bool isLocked;

  int get totalParticipants => speakerCount + listenerCount;
  bool get hasSpeakerSlot => speakerCount < maxSpeakers;

  factory VoiceRoom.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return VoiceRoom(
      id: doc.id,
      title: (d['title'] as String?) ?? 'Chai Table',
      vibeTag: (d['vibeTag'] as String?) ?? 'Late Night',
      hostUid: (d['hostUid'] as String?) ?? '',
      hostName: (d['hostName'] as String?) ?? 'Host',
      createdAt: _parseTimestamp(d['createdAt']),
      speakerCount: (d['speakerCount'] as num?)?.toInt() ?? 1,
      listenerCount: (d['listenerCount'] as num?)?.toInt() ?? 0,
      maxSpeakers: (d['maxSpeakers'] as num?)?.toInt() ?? 8,
      isLive: (d['isLive'] as bool?) ?? true,
      isLocked: (d['isLocked'] as bool?) ?? false,
    );
  }
}

/// Individual participant in a Chai Table audio room.
@immutable
class VoiceParticipant {
  const VoiceParticipant({
    required this.uid,
    required this.fakeName,
    required this.role,
    required this.isMuted,
    required this.handRaised,
    required this.speakingLevel,
    required this.joinedAt,
    this.ringCosmeticId,
  });

  final String uid;
  final String fakeName;
  final VoiceRole role;
  final bool isMuted;
  final bool handRaised;
  final double speakingLevel; // 0.0 to 1.0 audio energy
  final DateTime joinedAt;
  final String? ringCosmeticId;

  bool get isSpeaking => !isMuted && speakingLevel > 0.15;

  factory VoiceParticipant.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final roleStr = (d['role'] as String?) ?? 'listener';
    final role = VoiceRole.values.firstWhere(
      (r) => r.name == roleStr,
      orElse: () => VoiceRole.listener,
    );
    return VoiceParticipant(
      uid: doc.id,
      fakeName: (d['fakeName'] as String?) ?? 'Student',
      role: role,
      isMuted: (d['isMuted'] as bool?) ?? true,
      handRaised: (d['handRaised'] as bool?) ?? false,
      speakingLevel:
          ((d['speakingLevel'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      joinedAt: _parseTimestamp(d['joinedAt']),
      ringCosmeticId: d['ringCosmeticId'] as String?,
    );
  }
}

/// Per-DM disappearing message burn policy.
enum DmBurnPolicy {
  off(Duration.zero, 'Off', 'Messages stay until deleted'),
  fiveMinutes(Duration(minutes: 5), '5m', 'Auto-burns 5 minutes after send'),
  oneHour(Duration(hours: 1), '1h', 'Auto-burns 1 hour after send'),
  twentyFourHours(Duration(hours: 24), '24h', 'Auto-burns after 24 hours');

  const DmBurnPolicy(this.duration, this.shortLabel, this.description);
  final Duration duration;
  final String shortLabel;
  final String description;

  DateTime? computeExpiresAt(DateTime sentAt) {
    if (this == DmBurnPolicy.off) return null;
    return sentAt.add(duration);
  }

  static DmBurnPolicy fromName(String? raw) {
    return DmBurnPolicy.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => DmBurnPolicy.off,
    );
  }
}

/// Real-time screenshot event logged inside a Stranger DM thread.
@immutable
class ScreenshotEvent {
  const ScreenshotEvent({
    required this.id,
    required this.threadId,
    required this.actorUid,
    required this.actorName,
    required this.capturedAt,
  });

  final String id;
  final String threadId;
  final String actorUid;
  final String actorName;
  final DateTime capturedAt;

  factory ScreenshotEvent.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return ScreenshotEvent(
      id: doc.id,
      threadId: (d['threadId'] as String?) ?? '',
      actorUid: (d['actorUid'] as String?) ?? '',
      actorName: (d['actorName'] as String?) ?? 'Stranger',
      capturedAt: _parseTimestamp(d['capturedAt']),
    );
  }
}

/// Reply inside a collapsed message thread in Anonymous Chitchats.
@immutable
class ThreadReply {
  const ThreadReply({
    required this.id,
    required this.parentMessageId,
    required this.uid,
    required this.senderName,
    required this.text,
    required this.createdAt,
  });

  final String id;
  final String parentMessageId;
  final String uid;
  final String senderName;
  final String text;
  final DateTime createdAt;

  factory ThreadReply.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return ThreadReply(
      id: doc.id,
      parentMessageId: (d['parentMessageId'] as String?) ?? '',
      uid: (d['uid'] as String?) ?? '',
      senderName: (d['senderName'] as String?) ?? 'Student',
      text: (d['text'] as String?) ?? '',
      createdAt: _parseTimestamp(d['createdAt']),
    );
  }
}

/// Campus meme sticker definition (renders crisply with zero external CDN).
@immutable
class CampusSticker {
  const CampusSticker({
    required this.id,
    required this.pack,
    required this.title,
    required this.caption,
    required this.badgeText,
    required this.accentHex,
    this.requiresKarma = 0,
  });

  final String id;
  final String pack;
  final String title;
  final String caption;
  final String badgeText;
  final int accentHex;
  final int requiresKarma;
}

/// Campus Karma progression tiers.
enum KarmaTier {
  fresher(0, 'Fresher', 'Just walked through the GMCS gates'),
  canteenRegular(100, 'Canteen Regular', 'Known around the chai counter'),
  nightOwl(350, 'Night Owl', 'Owns the 2 AM hostel feed'),
  campusLegend(800, 'Campus Legend', 'Top confessions & AMA favorite'),
  gmcsPhantom(1500, 'GMCS Phantom', 'Mythical anonymous voice on campus');

  const KarmaTier(this.minPoints, this.label, this.subtitle);
  final int minPoints;
  final String label;
  final String subtitle;

  static KarmaTier forPoints(int points) {
    KarmaTier matched = KarmaTier.fresher;
    for (final tier in KarmaTier.values) {
      if (points >= tier.minPoints) matched = tier;
    }
    return matched;
  }

  KarmaTier? get nextTier {
    final idx = KarmaTier.values.indexOf(this);
    if (idx + 1 >= KarmaTier.values.length) return null;
    return KarmaTier.values[idx + 1];
  }
}

enum CosmeticKind { avatarRing, reactionPack, bonusTheme }

@immutable
class CosmeticItem {
  const CosmeticItem({
    required this.id,
    required this.kind,
    required this.name,
    required this.description,
    required this.requiredKarma,
    required this.previewHex,
  });

  final String id;
  final CosmeticKind kind;
  final String name;
  final String description;
  final int requiredKarma;
  final int previewHex;
}

@immutable
class KarmaProfile {
  const KarmaProfile({
    required this.uid,
    required this.points,
    required this.confessionRelates,
    required this.helpfulReplies,
    required this.amasHosted,
    required this.equippedRingId,
    required this.equippedReactionPackId,
    required this.equippedThemeId,
    required this.unlockedIds,
  });

  final String uid;
  final int points;
  final int confessionRelates;
  final int helpfulReplies;
  final int amasHosted;
  final String? equippedRingId;
  final String? equippedReactionPackId;
  final String? equippedThemeId;
  final List<String> unlockedIds;

  KarmaTier get tier => KarmaTier.forPoints(points);

  double get progressToNext {
    final next = tier.nextTier;
    if (next == null) return 1.0;
    final span = next.minPoints - tier.minPoints;
    if (span <= 0) return 1.0;
    return ((points - tier.minPoints) / span).clamp(0.0, 1.0);
  }

  bool canAfford(CosmeticItem item) =>
      points >= item.requiredKarma || unlockedIds.contains(item.id);

  bool isUnlocked(CosmeticItem item) => unlockedIds.contains(item.id);

  factory KarmaProfile.empty(String uid) => KarmaProfile(
        uid: uid,
        points: 0,
        confessionRelates: 0,
        helpfulReplies: 0,
        amasHosted: 0,
        equippedRingId: null,
        equippedReactionPackId: null,
        equippedThemeId: null,
        unlockedIds: const [],
      );

  factory KarmaProfile.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return KarmaProfile(
      uid: doc.id,
      points: (d['points'] as num?)?.toInt() ?? 0,
      confessionRelates: (d['confessionRelates'] as num?)?.toInt() ?? 0,
      helpfulReplies: (d['helpfulReplies'] as num?)?.toInt() ?? 0,
      amasHosted: (d['amasHosted'] as num?)?.toInt() ?? 0,
      equippedRingId: d['equippedRingId'] as String?,
      equippedReactionPackId: d['equippedReactionPackId'] as String?,
      equippedThemeId: d['equippedThemeId'] as String?,
      unlockedIds: List<String>.from((d['unlockedIds'] as List?) ?? const []),
    );
  }
}

/// Live Remote Config kill-switches & operational guardrails.
@immutable
class RemoteFeatureFlags {
  const RemoteFeatureFlags({
    this.maintenanceMode = false,
    this.maintenanceMessage = 'GMCS CAMPUS is upgrading. Back in 5 minutes.',
    this.afterHoursEnabled = true,
    this.chaiTableEnabled = true,
    this.crushRadarEnabled = true,
    this.popupRoomsEnabled = true,
    this.spotCheckinsEnabled = true,
    this.maxImageUploadKb = 450,
    this.maxVoiceBitrateKbps = 48,
    this.chatRateLimitPerMin = 24,
    this.minSupportedBuild = 50,
  });

  final bool maintenanceMode;
  final String maintenanceMessage;
  final bool afterHoursEnabled;
  final bool chaiTableEnabled;
  final bool crushRadarEnabled;
  final bool popupRoomsEnabled;
  final bool spotCheckinsEnabled;
  final int maxImageUploadKb;
  final int maxVoiceBitrateKbps;
  final int chatRateLimitPerMin;
  final int minSupportedBuild;

  RemoteFeatureFlags copyWith({
    bool? maintenanceMode,
    String? maintenanceMessage,
    bool? afterHoursEnabled,
    bool? chaiTableEnabled,
    bool? crushRadarEnabled,
    bool? popupRoomsEnabled,
    bool? spotCheckinsEnabled,
    int? maxImageUploadKb,
    int? maxVoiceBitrateKbps,
    int? chatRateLimitPerMin,
    int? minSupportedBuild,
  }) {
    return RemoteFeatureFlags(
      maintenanceMode: maintenanceMode ?? this.maintenanceMode,
      maintenanceMessage: maintenanceMessage ?? this.maintenanceMessage,
      afterHoursEnabled: afterHoursEnabled ?? this.afterHoursEnabled,
      chaiTableEnabled: chaiTableEnabled ?? this.chaiTableEnabled,
      crushRadarEnabled: crushRadarEnabled ?? this.crushRadarEnabled,
      popupRoomsEnabled: popupRoomsEnabled ?? this.popupRoomsEnabled,
      spotCheckinsEnabled: spotCheckinsEnabled ?? this.spotCheckinsEnabled,
      maxImageUploadKb: maxImageUploadKb ?? this.maxImageUploadKb,
      maxVoiceBitrateKbps: maxVoiceBitrateKbps ?? this.maxVoiceBitrateKbps,
      chatRateLimitPerMin: chatRateLimitPerMin ?? this.chatRateLimitPerMin,
      minSupportedBuild: minSupportedBuild ?? this.minSupportedBuild,
    );
  }
}

/// Compact blur-up placeholder + compressed upload metadata for Hostel Wi-Fi mode.
@immutable
class CompressedMediaResult {
  const CompressedMediaResult({
    required this.localPath,
    required this.originalBytes,
    required this.compressedBytes,
    required this.thumbHashBase64,
    required this.width,
    required this.height,
    required this.mimeType,
    this.bytes,
  });

  final String localPath;
  final int originalBytes;
  final int compressedBytes;
  final String thumbHashBase64;
  final int width;
  final int height;
  final String mimeType;
  final Uint8List? bytes;

  double get savingsPercent {
    if (originalBytes <= 0) return 0.0;
    return ((originalBytes - compressedBytes) / originalBytes * 100.0)
        .clamp(0.0, 99.0);
  }
}
