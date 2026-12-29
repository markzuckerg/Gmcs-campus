import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants.dart';

Timestamp? _ts(Object? v) => v is Timestamp ? v : null;
String _s(Object? v) => v is String ? v : '';

Map<String, List<String>> _parseReactions(Object? raw) {
  if (raw is! Map) return const {};
  final out = <String, List<String>>{};
  raw.forEach((key, value) {
    if (key is String && value is List) {
      final uids = value.whereType<String>().toList();
      if (uids.isNotEmpty) out[key] = uids;
    }
  });
  return out;
}

enum DeliveryState { sending, sent, failed }

class Profile {
  const Profile({
    required this.uid,
    required this.fakeName,
    required this.alertsOn,
    required this.banned,
    this.shadowBanned = false,
    this.mutedUntil,
    this.vibe = '',
    this.streakDays = 1,
    this.lastStreakDate = '',
    this.lastSeen,
    this.lastOpenChitchat,
    this.lastOpenConfessions,
    this.createdAt,
  });

  final String uid;
  final String fakeName;
  final bool alertsOn;
  final bool banned;
  final bool shadowBanned;
  final Timestamp? mutedUntil;
  final String vibe;
  final int streakDays;
  final String lastStreakDate;
  final Timestamp? lastSeen;
  final Timestamp? lastOpenChitchat;
  final Timestamp? lastOpenConfessions;
  final Timestamp? createdAt;

  bool get isMuted =>
      mutedUntil != null && mutedUntil!.toDate().isAfter(DateTime.now());

  factory Profile.fromMap(String id, Map<String, dynamic> m) {
    return Profile(
      uid: id,
      fakeName: _s(m['fakeName']),
      alertsOn: m['alertsOn'] != false,
      banned: m['banned'] == true,
      shadowBanned: m['shadowBanned'] == true,
      mutedUntil: _ts(m['mutedUntil']),
      vibe: _s(m['vibe']),
      streakDays: (m['streakDays'] as num?)?.toInt() ?? 1,
      lastStreakDate: _s(m['lastStreakDate']),
      lastSeen: _ts(m['lastSeen']),
      lastOpenChitchat: _ts(m['lastOpenChitchat']),
      lastOpenConfessions: _ts(m['lastOpenConfessions']),
      createdAt: _ts(m['createdAt']),
    );
  }

  factory Profile.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) =>
      Profile.fromMap(d.id, d.data() ?? const <String, dynamic>{});
}

class ReplyDraft {
  const ReplyDraft({
    required this.messageId,
    required this.senderName,
    required this.previewText,
  });

  final String messageId;
  final String senderName;
  final String previewText;
}

class MediaPayload {
  const MediaPayload({
    required this.url,
    required this.type,
    this.mediaPath = '',
    this.viewOnce = false,
    this.audioDurationMs = 0,
  });

  final String url;
  final String type;
  final String mediaPath;
  final bool viewOnce;
  final int audioDurationMs;
}

class ChatLine {
  const ChatLine({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.text,
    required this.createdAt,
    this.senderStreak = 0,
    this.replyToId = '',
    this.replyToText = '',
    this.replyToName = '',
    this.reactions = const {},
    this.mediaUrl = '',
    this.mediaType = '',
    this.viewOnce = false,
    this.viewedBy = const [],
    this.audioDurationMs = 0,
    this.editedAt,
    this.deleted = false,
    this.shadow = false,
    this.encrypted = false,
    this.nonce = '',
    this.deliveryState = DeliveryState.sent,
  });

  final String id;
  final String senderId;
  final String senderName;
  final int senderStreak;
  final String text;
  final DateTime createdAt;
  final String replyToId;
  final String replyToText;
  final String replyToName;
  final Map<String, List<String>> reactions;
  final String mediaUrl;
  final String mediaType;
  final bool viewOnce;
  final List<String> viewedBy;
  final int audioDurationMs;
  final DateTime? editedAt;
  final bool deleted;
  final bool shadow;
  final bool encrypted;
  final String nonce;
  final DeliveryState deliveryState;

  bool get hasReply => replyToId.isNotEmpty && replyToText.isNotEmpty;
  bool get hasMedia => mediaUrl.isNotEmpty && mediaType.isNotEmpty;
  bool get isEdited => editedAt != null;

  String get displayNameWithFlair =>
      senderStreak >= 3 ? '$senderName · ${senderStreak}d🔥' : senderName;

  bool canEditOrUnsend(String myUid, {DateTime? now}) {
    if (deleted || deliveryState != DeliveryState.sent) return false;
    if (senderId != myUid) return false;
    final ref = now ?? DateTime.now();
    return ref.difference(createdAt).inSeconds.abs() <=
        AppConstants.editWindowSeconds;
  }

  factory ChatLine.fromMap(String id, Map<String, dynamic> m) {
    final rawViewed = m['viewedBy'];
    return ChatLine(
      id: id,
      senderId: _s(m['senderId']),
      senderName: _s(m['senderName']),
      senderStreak: (m['senderStreak'] as num?)?.toInt() ?? 0,
      text: _s(m['text']),
      createdAt: _ts(m['createdAt'])?.toDate() ?? DateTime.now(),
      replyToId: _s(m['replyToId']),
      replyToText: _s(m['replyToText']),
      replyToName: _s(m['replyToName']),
      reactions: _parseReactions(m['reactions']),
      mediaUrl: _s(m['mediaUrl']),
      mediaType: _s(m['mediaType']),
      viewOnce: m['viewOnce'] == true,
      viewedBy: rawViewed is List ? rawViewed.whereType<String>().toList() : const [],
      audioDurationMs: (m['audioDurationMs'] as num?)?.toInt() ?? 0,
      editedAt: _ts(m['editedAt'])?.toDate(),
      deleted: m['deleted'] == true,
      shadow: m['shadow'] == true,
      encrypted: m['encrypted'] == true,
      nonce: _s(m['nonce']),
      deliveryState: DeliveryState.sent,
    );
  }

  factory ChatLine.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> d) =>
      ChatLine.fromMap(d.id, d.data());
}

class Post {
  const Post({
    required this.id,
    required this.text,
    required this.tag,
    required this.replyCount,
    required this.relateCount,
    required this.createdAt,
    this.reactions = const {},
    this.shadow = false,
  });

  final String id;
  final String text;
  final String tag;
  final int replyCount;
  final int relateCount;
  final DateTime createdAt;
  final Map<String, List<String>> reactions;
  final bool shadow;

  double hotScore(DateTime now) {
    final hours = now.difference(createdAt).inMinutes / 60.0;
    final engagement = relateCount + (replyCount * 2.0) + 1.0;
    return engagement / ((hours < 0 ? 0 : hours) + 2.0);
  }

  factory Post.fromMap(String id, Map<String, dynamic> m) {
    final tag = _s(m['tag']);
    return Post(
      id: id,
      text: _s(m['text']),
      tag: tag.isEmpty ? 'all' : tag,
      replyCount: (m['replyCount'] as num?)?.toInt() ?? 0,
      relateCount: (m['relateCount'] as num?)?.toInt() ?? 0,
      createdAt: _ts(m['createdAt'])?.toDate() ?? DateTime.now(),
      reactions: _parseReactions(m['reactions']),
      shadow: m['shadow'] == true,
    );
  }

  factory Post.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> d) =>
      Post.fromMap(d.id, d.data());
}

class AmaThread {
  const AmaThread({
    required this.id,
    required this.hostUid,
    required this.hostName,
    required this.title,
    required this.answeredCount,
    required this.createdAt,
  });

  final String id;
  final String hostUid;
  final String hostName;
  final String title;
  final int answeredCount;
  final DateTime createdAt;

  factory AmaThread.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data();
    return AmaThread(
      id: d.id,
      hostUid: _s(m['hostUid']),
      hostName: _s(m['hostName']),
      title: _s(m['title']),
      answeredCount: (m['answeredCount'] as num?)?.toInt() ?? 0,
      createdAt: _ts(m['createdAt'])?.toDate() ?? DateTime.now(),
    );
  }
}

class AmaQuestion {
  const AmaQuestion({
    required this.id,
    required this.question,
    required this.answered,
    required this.answerText,
    required this.createdAt,
  });

  final String id;
  final String question;
  final bool answered;
  final String answerText;
  final DateTime createdAt;

  factory AmaQuestion.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data();
    return AmaQuestion(
      id: d.id,
      question: _s(m['question']),
      answered: m['answered'] == true,
      answerText: _s(m['answerText']),
      createdAt: _ts(m['createdAt'])?.toDate() ?? DateTime.now(),
    );
  }
}

class CampusPoll {
  const CampusPoll({
    required this.id,
    required this.question,
    required this.options,
    required this.counts,
    required this.totalVotes,
    required this.createdByName,
    required this.scope,
    required this.createdAt,
  });

  final String id;
  final String question;
  final List<String> options;
  final List<int> counts;
  final int totalVotes;
  final String createdByName;
  final String scope;
  final DateTime createdAt;

  factory CampusPoll.fromMap(String id, Map<String, dynamic> m) {
    final rawOpts = m['options'];
    final opts = rawOpts is List ? rawOpts.whereType<String>().toList() : <String>[];
    final rawCounts = m['counts'];
    final counts = rawCounts is List
        ? rawCounts.map((e) => (e as num?)?.toInt() ?? 0).toList()
        : List<int>.filled(opts.length, 0);
    return CampusPoll(
      id: id,
      question: _s(m['question']),
      options: opts,
      counts: counts,
      totalVotes: (m['totalVotes'] as num?)?.toInt() ?? 0,
      createdByName: _s(m['createdByName']),
      scope: _s(m['scope']),
      createdAt: _ts(m['createdAt'])?.toDate() ?? DateTime.now(),
    );
  }

  factory CampusPoll.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> d) =>
      CampusPoll.fromMap(d.id, d.data());
}

class DailyPrompt {
  const DailyPrompt({required this.dateKey, required this.question});
  final String dateKey;
  final String question;
}

class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.action,
    required this.targetUid,
    required this.targetName,
    required this.detail,
    required this.createdAt,
  });

  final String id;
  final String action;
  final String targetUid;
  final String targetName;
  final String detail;
  final DateTime createdAt;

  factory AuditEntry.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data();
    return AuditEntry(
      id: d.id,
      action: _s(m['action']),
      targetUid: _s(m['targetUid']),
      targetName: _s(m['targetName']),
      detail: _s(m['detail']),
      createdAt: _ts(m['createdAt'])?.toDate() ?? DateTime.now(),
    );
  }
}

class CampusStats {
  const CampusStats({
    this.totalUsers = 0,
    this.totalChitchats = 0,
    this.totalConfessions = 0,
    this.totalDms = 0,
  });

  final int totalUsers;
  final int totalChitchats;
  final int totalConfessions;
  final int totalDms;

  factory CampusStats.fromMap(Map<String, dynamic> m) {
    return CampusStats(
      totalUsers: (m['totalUsers'] as num?)?.toInt() ?? 0,
      totalChitchats: (m['totalChitchats'] as num?)?.toInt() ?? 0,
      totalConfessions: (m['totalConfessions'] as num?)?.toInt() ?? 0,
      totalDms: (m['totalDms'] as num?)?.toInt() ?? 0,
    );
  }
}

class Peer {
  const Peer({
    required this.uid,
    required this.fakeName,
    required this.lastText,
    required this.lastAt,
    required this.unread,
    required this.conversationId,
    required this.gen,
    required this.blocked,
  });

  final String uid;
  final String fakeName;
  final String lastText;
  final DateTime? lastAt;
  final bool unread;
  final String conversationId;
  final int gen;
  final bool blocked;

  factory Peer.fromMap(String id, Map<String, dynamic> m) {
    return Peer(
      uid: id,
      fakeName: _s(m['fakeName']),
      lastText: _s(m['lastText']),
      lastAt: _ts(m['lastAt'])?.toDate(),
      unread: (m['unread'] is num) ? (m['unread'] as num).toInt() > 0 : m['unread'] == true,
      conversationId: _s(m['conversationId']),
      gen: (m['gen'] as num?)?.toInt() ?? 0,
      blocked: m['blocked'] == true,
    );
  }

  factory Peer.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> d) =>
      Peer.fromMap(d.id, d.data());
}

class DirUser {
  const DirUser(
    this.uid,
    this.fakeName,
    this.banned, {
    this.shadowBanned = false,
    this.mutedUntil,
    this.vibe = '',
    this.streakDays = 1,
    this.lastSeen,
  });

  final String uid;
  final String fakeName;
  final bool banned;
  final bool shadowBanned;
  final DateTime? mutedUntil;
  final String vibe;
  final int streakDays;
  final DateTime? lastSeen;

  bool get isMuted => mutedUntil != null && mutedUntil!.isAfter(DateTime.now());
}

class TypingUser {
  const TypingUser(this.uid, this.fakeName, this.until);

  final String uid;
  final String fakeName;
  final DateTime until;

  bool get active => until.isAfter(DateTime.now());
}

class Hide {
  const Hide(this.uid, this.fakeName, this.until, {this.blockedBy = ''});

  final String uid;
  final String fakeName;
  final DateTime? until;
  final String blockedBy;

  bool get active => until != null && until!.isAfter(DateTime.now());
  bool canUnblock(String myUid) => blockedBy.isEmpty || blockedBy == myUid;
}

class RoomPulse {
  const RoomPulse(this.updatedAt, this.updatedBy, {this.pinnedText = ''});

  final DateTime? updatedAt;
  final String updatedBy;
  final String pinnedText;
}

class Author {
  const Author(this.uid, this.fakeName);

  final String uid;
  final String fakeName;
}

class Report {
  const Report({
    required this.id,
    required this.kind,
    required this.targetId,
    required this.postId,
    required this.preview,
    required this.createdAt,
  });

  final String id;
  final String kind;
  final String targetId;
  final String postId;
  final String preview;
  final DateTime createdAt;

  factory Report.fromMap(String id, Map<String, dynamic> m) {
    return Report(
      id: id,
      kind: _s(m['kind']),
      targetId: _s(m['targetId']),
      postId: _s(m['postId']),
      preview: _s(m['preview']),
      createdAt: _ts(m['createdAt'])?.toDate() ?? DateTime.now(),
    );
  }

  factory Report.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> d) =>
      Report.fromMap(d.id, d.data());
}
