import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v6.0 — Production Domain Models
/// Track 1: Anonymous Notes & PYQ Vault, 75% Attendance & Bunk Calculator,
///          Campus Marketplace & Lost-and-Found
/// Track 2: Midnight Campus Quiz Duel, Campus Time Capsule
/// Track 3: WebRTC Audio Peer State, X25519 + AES-GCM E2EE Key Bundle
/// ----------------------------------------------------------------------------

DateTime _tsV6(dynamic raw, {DateTime? fallback}) {
  if (raw is Timestamp) return raw.toDate();
  if (raw is DateTime) return raw;
  if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
  if (raw is String) {
    final p = DateTime.tryParse(raw);
    if (p != null) return p;
  }
  return fallback ?? DateTime.now();
}

/// Anonymous academic note, slide summary, or previous-year viva question.
@immutable
class CampusNoteDrop {
  const CampusNoteDrop({
    required this.id,
    required this.subject,
    required this.profYear,
    required this.title,
    required this.contentSummary,
    required this.uploaderUid,
    required this.uploaderName,
    required this.upvotes,
    required this.upvoterUids,
    required this.createdAt,
    this.attachmentUrl,
    this.attachmentType,
    this.isPyq = false,
  });

  final String id;
  final String subject;
  final String profYear;
  final String title;
  final String contentSummary;
  final String uploaderUid;
  final String uploaderName;
  final int upvotes;
  final List<String> upvoterUids;
  final DateTime createdAt;
  final String? attachmentUrl;
  final String? attachmentType;
  final bool isPyq;

  bool isUpvotedBy(String uid) => upvoterUids.contains(uid);

  factory CampusNoteDrop.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return CampusNoteDrop(
      id: doc.id,
      subject: (d['subject'] as String?) ?? 'Anatomy',
      profYear: (d['profYear'] as String?) ?? '1st Prof',
      title: (d['title'] as String?) ?? 'Untitled Note',
      contentSummary: (d['contentSummary'] as String?) ?? '',
      uploaderUid: (d['uploaderUid'] as String?) ?? '',
      uploaderName: (d['uploaderName'] as String?) ?? 'Anonymous',
      upvotes: (d['upvotes'] as num?)?.toInt() ?? 0,
      upvoterUids: List<String>.from((d['upvoterUids'] as List?) ?? const []),
      createdAt: _tsV6(d['createdAt']),
      attachmentUrl: d['attachmentUrl'] as String?,
      attachmentType: d['attachmentType'] as String?,
      isPyq: (d['isPyq'] as bool?) ?? false,
    );
  }
}

/// Private on-device subject attendance record for 75% NMC threshold math.
@immutable
class SubjectAttendance {
  const SubjectAttendance({
    required this.id,
    required this.subjectName,
    required this.attended,
    required this.totalHeld,
    this.targetPercent = 75.0,
  });

  final String id;
  final String subjectName;
  final int attended;
  final int totalHeld;
  final double targetPercent;

  double get currentPercent =>
      totalHeld <= 0 ? 100.0 : (attended / totalHeld) * 100.0;

  bool get isSafe => currentPercent >= targetPercent;

  /// Exact number of consecutive upcoming classes you can safely bunk
  /// while remaining at or above [targetPercent].
  int get safeBunksAvailable {
    if (totalHeld <= 0 || targetPercent <= 0) return 0;
    final maxTotal = (attended * 100.0 / targetPercent).floor();
    final bunks = maxTotal - totalHeld;
    return bunks > 0 ? bunks : 0;
  }

  /// Exact number of consecutive upcoming classes you MUST attend
  /// to recover back to [targetPercent].
  int get classesNeededToRecover {
    if (isSafe || targetPercent >= 100.0) return 0;
    final ratio = targetPercent / 100.0;
    final needed = ((ratio * totalHeld - attended) / (1.0 - ratio)).ceil();
    return needed > 0 ? needed : 0;
  }

  SubjectAttendance copyWith({
    String? subjectName,
    int? attended,
    int? totalHeld,
    double? targetPercent,
  }) {
    return SubjectAttendance(
      id: id,
      subjectName: subjectName ?? this.subjectName,
      attended: attended ?? this.attended,
      totalHeld: totalHeld ?? this.totalHeld,
      targetPercent: targetPercent ?? this.targetPercent,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'subjectName': subjectName,
        'attended': attended,
        'totalHeld': totalHeld,
        'targetPercent': targetPercent,
      };

  factory SubjectAttendance.fromJson(Map<String, dynamic> json) {
    return SubjectAttendance(
      id: (json['id'] as String?) ?? '',
      subjectName: (json['subjectName'] as String?) ?? 'Subject',
      attended: (json['attended'] as num?)?.toInt() ?? 0,
      totalHeld: (json['totalHeld'] as num?)?.toInt() ?? 0,
      targetPercent: (json['targetPercent'] as num?)?.toDouble() ?? 75.0,
    );
  }
}

enum ListingKind { buySell, lostFound }

/// Anonymous-until-DM Campus Marketplace & Lost-and-Found listing.
@immutable
class CampusListing {
  const CampusListing({
    required this.id,
    required this.kind,
    required this.title,
    required this.description,
    required this.category,
    required this.priceInr,
    required this.sellerUid,
    required this.sellerName,
    required this.createdAt,
    required this.resolved,
    this.locationHint,
  });

  final String id;
  final ListingKind kind;
  final String title;
  final String description;
  final String category;
  final int priceInr; // 0 for Lost & Found or free giveaway
  final String sellerUid;
  final String sellerName;
  final DateTime createdAt;
  final bool resolved;
  final String? locationHint;

  factory CampusListing.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final kindRaw = (d['kind'] as String?) ?? 'buySell';
    return CampusListing(
      id: doc.id,
      kind: ListingKind.values.firstWhere(
        (k) => k.name == kindRaw,
        orElse: () => ListingKind.buySell,
      ),
      title: (d['title'] as String?) ?? 'Item',
      description: (d['description'] as String?) ?? '',
      category: (d['category'] as String?) ?? 'Books',
      priceInr: (d['priceInr'] as num?)?.toInt() ?? 0,
      sellerUid: (d['sellerUid'] as String?) ?? '',
      sellerName: (d['sellerName'] as String?) ?? 'Student',
      createdAt: _tsV6(d['createdAt']),
      resolved: (d['resolved'] as bool?) ?? false,
      locationHint: d['locationHint'] as String?,
    );
  }
}

/// Rapid-fire Midnight Campus Trivia question.
@immutable
class QuizQuestion {
  const QuizQuestion({
    required this.id,
    required this.category,
    required this.prompt,
    required this.options,
    required this.correctIndex,
    required this.explanation,
  });

  final String id;
  final String category;
  final String prompt;
  final List<String> options;
  final int correctIndex;
  final String explanation;
}

/// Weekly anonymous Midnight Quiz leaderboard entry.
@immutable
class QuizLeaderboardEntry {
  const QuizLeaderboardEntry({
    required this.uid,
    required this.fakeName,
    required this.bestScore,
    required this.totalPlayed,
    required this.fastestMs,
    required this.weekKey,
  });

  final String uid;
  final String fakeName;
  final int bestScore;
  final int totalPlayed;
  final int fastestMs;
  final String weekKey;

  factory QuizLeaderboardEntry.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? const <String, dynamic>{};
    return QuizLeaderboardEntry(
      uid: (d['uid'] as String?) ?? doc.id,
      fakeName: (d['fakeName'] as String?) ?? 'Student',
      bestScore: (d['bestScore'] as num?)?.toInt() ?? 0,
      totalPlayed: (d['totalPlayed'] as num?)?.toInt() ?? 0,
      fastestMs: (d['fastestMs'] as num?)?.toInt() ?? 120000,
      weekKey: (d['weekKey'] as String?) ?? '',
    );
  }
}

/// Sealed anonymous Campus Time Capsule locked until a future milestone date.
@immutable
class TimeCapsuleEntry {
  const TimeCapsuleEntry({
    required this.id,
    required this.milestoneTitle,
    required this.message,
    required this.authorUid,
    required this.unlockAt,
    required this.createdAt,
    required this.reactionsCount,
  });

  final String id;
  final String milestoneTitle;
  final String message;
  final String authorUid;
  final DateTime unlockAt;
  final DateTime createdAt;
  final int reactionsCount;

  bool isUnlocked({DateTime? now}) =>
      !(now ?? DateTime.now()).isBefore(unlockAt);

  Duration timeUntilUnlock({DateTime? now}) {
    final n = now ?? DateTime.now();
    return n.isBefore(unlockAt) ? unlockAt.difference(n) : Duration.zero;
  }

  String countdownLabel({DateTime? now}) {
    final d = timeUntilUnlock(now: now);
    if (d == Duration.zero) return 'Unlocked';
    if (d.inDays > 0) return 'Unlocks in ${d.inDays}d ${d.inHours.remainder(24)}h';
    if (d.inHours > 0) return 'Unlocks in ${d.inHours}h ${d.inMinutes.remainder(60)}m';
    return 'Unlocks in ${d.inMinutes}m';
  }

  factory TimeCapsuleEntry.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return TimeCapsuleEntry(
      id: doc.id,
      milestoneTitle: (d['milestoneTitle'] as String?) ?? 'After Prof Exams',
      message: (d['message'] as String?) ?? '',
      authorUid: (d['authorUid'] as String?) ?? '',
      unlockAt: _tsV6(d['unlockAt']),
      createdAt: _tsV6(d['createdAt']),
      reactionsCount: (d['reactionsCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Public X25519 key bundle published per student for Stranger DM E2EE.
@immutable
class E2eePublicKeyBundle {
  const E2eePublicKeyBundle({
    required this.uid,
    required this.publicKeyBase64,
    required this.keyVersion,
    required this.updatedAt,
  });

  final String uid;
  final String publicKeyBase64;
  final int keyVersion;
  final DateTime updatedAt;

  factory E2eePublicKeyBundle.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? const <String, dynamic>{};
    return E2eePublicKeyBundle(
      uid: doc.id,
      publicKeyBase64: (d['publicKeyBase64'] as String?) ?? '',
      keyVersion: (d['keyVersion'] as num?)?.toInt() ?? 1,
      updatedAt: _tsV6(d['updatedAt']),
    );
  }
}
