import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// Offline-first local JSON cache so Chitchats & Confessions open instantly
/// with zero loading spinner even on weak campus Wi-Fi.
class LocalCache {
  static const int _maxCachedItems = 60;

  static Future<void> saveChatLines(
    String cacheKey,
    List<ChatLine> lines, {
    String uidScope = '',
  }) async {
    if (cacheKey.contains('after_hours')) return;
    try {
      final p = await SharedPreferences.getInstance();
      final safeLines = lines.where((l) => !l.encrypted).toList();
      final tail = safeLines.length > _maxCachedItems
          ? safeLines.sublist(safeLines.length - _maxCachedItems)
          : safeLines;
      final encoded = tail
          .map(
            (l) => {
              'id': l.id,
              'senderId': l.senderId,
              'senderName': l.senderName,
              'senderStreak': l.senderStreak,
              'text': l.text,
              'createdAtMs': l.createdAt.millisecondsSinceEpoch,
              'replyToId': l.replyToId,
              'replyToText': l.replyToText,
              'replyToName': l.replyToName,
              'deleted': l.deleted,
            },
          )
          .toList();
      final scoped = uidScope.isEmpty ? 'cache_$cacheKey' : 'cache_${uidScope}_$cacheKey';
      await p.setString(scoped, jsonEncode(encoded));
    } catch (_) {}
  }

  static Future<void> clearAll() async {
    try {
      final p = await SharedPreferences.getInstance();
      for (final k in p.getKeys().where((k) => k.startsWith('cache_')).toList()) {
        await p.remove(k);
      }
    } catch (_) {}
  }

  static Future<List<ChatLine>> loadChatLines(
    String cacheKey, {
    String uidScope = '',
  }) async {
    if (cacheKey.contains('after_hours')) return const [];
    try {
      final p = await SharedPreferences.getInstance();
      final scoped = uidScope.isEmpty ? 'cache_$cacheKey' : 'cache_${uidScope}_$cacheKey';
      final raw = p.getString(scoped);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded.whereType<Map<String, dynamic>>().map((m) {
        return ChatLine(
          id: (m['id'] as String?) ?? '',
          senderId: (m['senderId'] as String?) ?? '',
          senderName: (m['senderName'] as String?) ?? '',
          senderStreak: (m['senderStreak'] as num?)?.toInt() ?? 0,
          text: (m['text'] as String?) ?? '',
          createdAt: DateTime.fromMillisecondsSinceEpoch(
            (m['createdAtMs'] as num?)?.toInt() ?? 0,
          ),
          replyToId: (m['replyToId'] as String?) ?? '',
          replyToText: (m['replyToText'] as String?) ?? '',
          replyToName: (m['replyToName'] as String?) ?? '',
          deleted: m['deleted'] == true,
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveConfessions(List<Post> posts) async {
    try {
      final p = await SharedPreferences.getInstance();
      final head = posts.take(40).map(
            (post) => {
              'id': post.id,
              'text': post.text,
              'tag': post.tag,
              'replyCount': post.replyCount,
              'relateCount': post.relateCount,
              'createdAtMs': post.createdAt.millisecondsSinceEpoch,
            },
          ).toList();
      await p.setString('cache_confessions', jsonEncode(head));
    } catch (_) {}
  }

  static Future<List<Post>> loadConfessions() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString('cache_confessions');
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded.whereType<Map<String, dynamic>>().map((m) {
        return Post(
          id: (m['id'] as String?) ?? '',
          text: (m['text'] as String?) ?? '',
          tag: (m['tag'] as String?) ?? 'all',
          replyCount: (m['replyCount'] as num?)?.toInt() ?? 0,
          relateCount: (m['relateCount'] as num?)?.toInt() ?? 0,
          createdAt: DateTime.fromMillisecondsSinceEpoch(
            (m['createdAtMs'] as num?)?.toInt() ?? 0,
          ),
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }
}
