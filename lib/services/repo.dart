import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:intl/intl.dart';

import '../core/constants.dart';
import '../core/exceptions.dart';
import '../core/utils.dart';
import '../models/models.dart';
import '../models/v5_models.dart';
import 'e2ee_x25519_service.dart';
import 'local_cache.dart';

Timestamp get farFuture => Timestamp.fromDate(
      DateTime.now().toUtc().add(const Duration(days: 3400)),
    );

typedef Rows<T> = Stream<List<T>>;

class Repo {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final Map<String, int> _nextAt = {};
  final Map<String, int> _typingLastSent = {};

  String? get uid => _auth.currentUser?.uid;
  String? get phone => _auth.currentUser?.phoneNumber;
  String? get email => _auth.currentUser?.email;
  bool _isAdminClaim = false;
  bool get isOwner => _isAdminClaim;

  Future<void> refreshAdminClaim() async {
    try {
      final res = await _auth.currentUser?.getIdTokenResult(true);
      _isAdminClaim = res?.claims?['admin'] == true;
    } catch (_) {
      _isAdminClaim = false;
    }
  }

  DocumentReference<Map<String, dynamic>> _user(String id) =>
      _db.collection('users').doc(id);

  DocumentReference<Map<String, dynamic>> _hide(String owner, String other) =>
      _user(owner).collection('hides').doc(other);

  DocumentReference<Map<String, dynamic>> _inbox(String owner, String other) =>
      _db.collection('inbox').doc(owner).collection('peers').doc(other);

  DocumentReference<Map<String, dynamic>> _room(String name) =>
      _db.collection('rooms').doc(name);

  CollectionReference<Map<String, dynamic>> _posts() =>
      _room('confessions').collection('posts');

  /// Pre-generated Firestore id so the optimistic stub can stay until the echo arrives.
  String newMessageId() => _db.collection('rooms').doc().id;

  // ---- Profile, Presence, Streaks & Tokens -------------------------------

  Future<Profile?> loadMe() async {
    final id = uid;
    await refreshAdminClaim();
    if (id == null) return null;
    final snap = await _user(id).get();
    return snap.exists ? Profile.fromDoc(snap) : null;
  }

  Stream<Profile?> meStream() {
    final id = uid;
    if (id == null) return const Stream.empty();
    return _user(id)
        .snapshots()
        .map((s) => s.exists ? Profile.fromDoc(s) : null);
  }

  Future<void> touchPresence() async {
    final id = uid;
    if (id == null) return;
    try {
      await _user(id).update({'lastSeen': FieldValue.serverTimestamp()});
    } catch (_) {}
  }

  /// Automatically increments consecutive-day campus streak on daily visit.
  Future<void> updateDailyStreak(Profile me) async {
    try {
      await FirebaseFunctions.instanceFor(region: 'asia-south1')
          .httpsCallable('recordDailyStreakIST')
          .call<void>();
    } catch (_) {}
  }

  Future<void> setVibe(String vibe) async {
    final id = uid;
    if (id == null) return;
    final cleaned = vibe.trim();
    if (cleaned.length > 32) {
      throw const CampusException('Keep your vibe under 32 characters.');
    }
    await _user(id).update({'vibe': cleaned});
  }

  Future<void> saveToken([String? explicitToken]) async {
    final id = uid;
    if (id == null) return;
    final token = explicitToken ?? await FirebaseMessaging.instance.getToken();
    if (token == null || token.isEmpty) return;
    await _db
        .collection('tokens')
        .doc(id)
        .collection('devices')
        .doc(_tokenKey(token))
        .set({
      'token': token,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> signOut() async {
    final id = uid;
    if (id != null) {
      try {
        final token = await FirebaseMessaging.instance.getToken();
        if (token != null && token.isNotEmpty) {
          await _db
              .collection('tokens')
              .doc(id)
              .collection('devices')
              .doc(_tokenKey(token))
              .delete();
        }
      } catch (_) {}
    }
    _isAdminClaim = false;
    await LocalCache.clearAll();
    await _auth.signOut();
  }

  Future<void> deleteAccount() async {
    final fn = FirebaseFunctions.instanceFor(region: 'asia-south1')
        .httpsCallable('deleteMyAccountComplete');
    await fn.call<void>();
    _isAdminClaim = false;
    await LocalCache.clearAll();
    try {
      await _auth.signOut();
    } catch (_) {}
  }

  Future<void> claimName(String raw) async {
    final id = uid;
    if (id == null) throw const CampusException('Not signed in.');
    final name = cleanName(raw);
    if (name == null) {
      throw const CampusException(
        'Use 3 to 16 letters, numbers, or spaces. Pick another name if that one is reserved.',
      );
    }
    final key = name.toLowerCase();
    final phoneNumber = phone;
    final emailAddress = email;
    if ((phoneNumber == null || phoneNumber.isEmpty) &&
        (emailAddress == null || emailAddress.isEmpty)) {
      throw const CampusException('Sign in again to continue.');
    }
    final today = DateFormat('yyyy-MM-dd').format(istNow());

    final ok = await _db.runTransaction<bool>((tx) async {
      final nameRef = _db.collection('names').doc(key);
      final userRef = _user(id);
      final privateRef = _db.collection('private').doc(id);
      final nameSnap = await tx.get(nameRef);
      final userSnap = await tx.get(userRef);
      final privSnap = await tx.get(privateRef);
      if (nameSnap.exists && nameSnap.data()?['uid'] != id) return false;
      if (!nameSnap.exists) tx.set(nameRef, {'uid': id});
      if (!userSnap.exists) {
        tx.set(userRef, {
          'fakeName': name,
          'fakeNameKey': key,
          'alertsOn': true,
          'banned': false,
          'shadowBanned': false,
          'vibe': '',
          'streakDays': 1,
          'lastStreakDate': today,
          'latchChitchat': false,
          'latchConfessions': false,
          'lastSeen': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      if (!privSnap.exists && phoneNumber != null && phoneNumber.isNotEmpty) {
        tx.set(privateRef, {'phone': phoneNumber});
      }
      return true;
    });
    if (!ok) throw const CampusException('That name is taken.');
  }

  Future<void> setAlerts(bool on) async {
    final id = uid;
    if (id == null) return;
    await _user(id).update({'alertsOn': on});
  }

  // ---- Streams -----------------------------------------------------------

  Stream<RoomPulse> roomPulse(String room) => _room(room).snapshots().map((s) {
        final m = s.data();
        final t = m?['updatedAt'];
        return RoomPulse(
          t is Timestamp ? t.toDate() : null,
          (m?['updatedBy'] as String?) ?? '',
          pinnedText: (m?['pinnedText'] as String?) ?? '',
        );
      });

  Future<void> setPinnedAnnouncement(String room, String text) async {
    if (!isOwner) return;
    await _room(room).set(
      {'pinnedText': text.trim(), 'pinnedAt': FieldValue.serverTimestamp()},
      SetOptions(merge: true),
    );
    await _logAudit('PIN_ANNOUNCEMENT', room, room, text.trim());
  }

  Stream<DailyPrompt?> dailyPromptStream() =>
      _db.collection('prompts').doc('current').snapshots().map((s) {
        if (!s.exists) return null;
        final m = s.data() ?? const <String, dynamic>{};
        final q = (m['question'] as String?) ?? '';
        if (q.isEmpty) return null;
        return DailyPrompt(
          dateKey: (m['dateKey'] as String?) ?? '',
          question: q,
        );
      });

  // ---- Hot Seat Anonymous AMAs -------------------------------------------

  Rows<AmaThread> amasStream() => _db
      .collection('amas')
      .orderBy('createdAt', descending: true)
      .limit(20)
      .snapshots()
      .map((snap) => snap.docs.map(AmaThread.fromDoc).toList());

  Future<void> createAma(Profile me, String rawTitle) =>
      _paced('ama', 60000, () async {
        final title = normalizeUserText(rawTitle, 140);
        final batch = _db.batch();
        batch.set(_db.collection('amas').doc(), {
          'hostUid': me.uid,
          'hostName': me.fakeName,
          'title': title,
          'answeredCount': 0,
          'createdAt': FieldValue.serverTimestamp(),
          'expiresAt': Timestamp.fromDate(
            DateTime.now().add(const Duration(hours: 24)),
          ),
        });
        batch
            .update(_user(me.uid), {'lastAmaAt': FieldValue.serverTimestamp()});
        await batch.commit();
      });

  Rows<AmaQuestion> amaQuestionsStream(String amaId, {required bool isHost}) {
    final col = _db.collection('amas').doc(amaId).collection('questions');
    final query = isHost
        ? col.orderBy('createdAt', descending: true)
        : col
            .where('answered', isEqualTo: true)
            .orderBy('createdAt', descending: true);
    return query
        .limit(60)
        .snapshots()
        .map((snap) => snap.docs.map(AmaQuestion.fromDoc).toList());
  }

  Future<void> askAmaQuestion(String amaId, String rawQuestion) async {
    final q = normalizeUserText(rawQuestion, 300);
    await _db.collection('amas').doc(amaId).collection('questions').add({
      'question': q,
      'answered': false,
      'answerText': '',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> answerAmaQuestion(
    String amaId,
    String questionId,
    String rawAnswer,
  ) async {
    final ans = normalizeUserText(rawAnswer, 500);
    final batch = _db.batch();
    batch.update(
      _db.collection('amas').doc(amaId).collection('questions').doc(questionId),
      {
        'answered': true,
        'answerText': ans,
        'answeredAt': FieldValue.serverTimestamp(),
      },
    );
    batch.update(
      _db.collection('amas').doc(amaId),
      {'answeredCount': FieldValue.increment(1)},
    );
    await batch.commit();
  }

  Future<void> deleteAmaQuestion(String amaId, String questionId) => _db
      .collection('amas')
      .doc(amaId)
      .collection('questions')
      .doc(questionId)
      .delete();

  Future<void> deleteAma(String amaId) =>
      _db.collection('amas').doc(amaId).delete();

  // ---- Polls -------------------------------------------------------------

  Rows<CampusPoll> pollsStream(String scope) => _db
      .collection('polls')
      .where('scope', isEqualTo: scope)
      .orderBy('createdAt', descending: true)
      .limit(10)
      .snapshots()
      .map((snap) => snap.docs.map(CampusPoll.fromDoc).toList());

  Future<int?> myPollVote(String pollId) async {
    final id = uid;
    if (id == null) return null;
    final snap = await _db
        .collection('polls')
        .doc(pollId)
        .collection('votes')
        .doc(id)
        .get();
    if (!snap.exists) return null;
    return (snap.data()?['optionIndex'] as num?)?.toInt();
  }

  Future<void> createPoll({
    required Profile me,
    required String scope,
    required String question,
    required List<String> options,
  }) =>
      _paced('poll', 30000, () async {
        final q = normalizeUserText(question, 140);
        final cleanOpts = options
            .map((o) => o.trim())
            .where((o) => o.isNotEmpty)
            .take(4)
            .toList();
        if (cleanOpts.length < 2) {
          throw const CampusException('Add at least 2 poll options.');
        }
        final batch = _db.batch();
        batch.set(_db.collection('polls').doc(), {
          'question': q,
          'options': cleanOpts,
          'counts': List<int>.filled(cleanOpts.length, 0),
          'totalVotes': 0,
          'createdBy': me.uid,
          'createdByName': me.fakeName,
          'scope': scope,
          'createdAt': FieldValue.serverTimestamp(),
          'expiresAt': Timestamp.fromDate(
            DateTime.now().add(const Duration(hours: 24)),
          ),
        });
        batch.update(
          _user(me.uid),
          {'lastPollAt': FieldValue.serverTimestamp()},
        );
        await batch.commit();
      });

  Future<void> votePoll(String pollId, int optionIndex) async {
    final id = uid;
    if (id == null) return;
    final pollRef = _db.collection('polls').doc(pollId);
    final voteRef = pollRef.collection('votes').doc(id);
    await _db.runTransaction<void>((tx) async {
      final voteSnap = await tx.get(voteRef);
      if (voteSnap.exists) {
        throw const CampusException('You already voted on this poll.');
      }
      final pollSnap = await tx.get(pollRef);
      if (!pollSnap.exists) return;
      final rawCounts = pollSnap.data()?['counts'];
      final counts = rawCounts is List
          ? rawCounts.map((e) => (e as num?)?.toInt() ?? 0).toList()
          : <int>[];
      if (optionIndex < 0 || optionIndex >= counts.length) return;
      tx.set(voteRef, {
        'optionIndex': optionIndex,
        'votedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // ---- Core Streams ------------------------------------------------------

  Rows<Peer> peersStream() {
    final id = uid;
    if (id == null) return const Stream.empty();
    return _db
        .collection('inbox')
        .doc(id)
        .collection('peers')
        .snapshots()
        .map((snap) {
      final list = snap.docs.map(Peer.fromDoc).toList();
      list.sort(
        (a, b) => (b.lastAt?.millisecondsSinceEpoch ?? 0)
            .compareTo(a.lastAt?.millisecondsSinceEpoch ?? 0),
      );
      return list;
    });
  }

  Rows<DirUser> usersStream() =>
      _db.collection('users').snapshots().map((snap) {
        final list = snap.docs.map((d) {
          final m = d.data();
          final ls = m['lastSeen'];
          final mu = m['mutedUntil'];
          return DirUser(
            d.id,
            (m['fakeName'] as String?) ?? '',
            m['banned'] == true,
            shadowBanned: m['shadowBanned'] == true,
            mutedUntil: mu is Timestamp ? mu.toDate() : null,
            vibe: (m['vibe'] as String?) ?? '',
            streakDays: (m['streakDays'] as num?)?.toInt() ?? 1,
            lastSeen: ls is Timestamp ? ls.toDate() : null,
          );
        }).toList();
        list.sort(
          (a, b) =>
              a.fakeName.toLowerCase().compareTo(b.fakeName.toLowerCase()),
        );
        return list;
      });

  Rows<DirUser> bannedStream() =>
      _db.collection('users').where('banned', isEqualTo: true).snapshots().map(
            (snap) => snap.docs
                .map(
                  (d) => DirUser(
                    d.id,
                    (d.data()['fakeName'] as String?) ?? '',
                    true,
                  ),
                )
                .toList(),
          );

  Stream<Map<String, Hide>> hidesStream() {
    final id = uid;
    if (id == null) return const Stream.empty();
    return _user(id).collection('hides').snapshots().map((snap) {
      final out = <String, Hide>{};
      for (final d in snap.docs) {
        final m = d.data();
        final u = m['until'];
        out[d.id] = Hide(
          d.id,
          (m['fakeName'] as String?) ?? '',
          u is Timestamp ? u.toDate() : null,
          blockedBy: (m['blockedBy'] as String?) ?? '',
        );
      }
      return out;
    });
  }

  Stream<Set<String>> mineStream(String kind) {
    final id = uid;
    if (id == null) return const Stream.empty();
    return _user(id)
        .collection('mine')
        .doc(kind)
        .collection('ids')
        .snapshots()
        .map((snap) => snap.docs.map((d) => d.id).toSet());
  }

  Rows<ChatLine> roomMessagesStream(
    String room, {
    int limit = AppConstants.chitchatPageSize,
  }) =>
      _room(room)
          .collection('messages')
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots()
          .map(
            (snap) =>
                snap.docs.map(ChatLine.fromDoc).toList().reversed.toList(),
          );

  Rows<ChatLine> chitchatStream({int limit = AppConstants.chitchatPageSize}) =>
      roomMessagesStream('chitchats', limit: limit);

  Rows<ChatLine> afterHoursStream({
    int limit = AppConstants.chitchatPageSize,
  }) =>
      roomMessagesStream('after_hours', limit: limit);

  Rows<Post> postsStream({int limit = AppConstants.confessionsPageSize}) =>
      _posts()
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots()
          .map((snap) => snap.docs.map(Post.fromDoc).toList());

  Rows<ChatLine> repliesStream(String postId) => _posts()
      .doc(postId)
      .collection('replies')
      .orderBy('createdAt')
      .snapshots()
      .map((snap) => snap.docs.map(ChatLine.fromDoc).toList());

  Rows<ChatLine> dmStream(
    String conversationId, {
    int limit = AppConstants.dmPageSize,
  }) {
    final e2ee = E2eeX25519Service(firestore: _db);
    final peerKeyCache = <String, String?>{};
    return _db
        .collection('conversations')
        .doc(conversationId)
        .collection('messages')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .asyncMap((snap) async {
      final myUid = uid ?? '';
      final out = <ChatLine>[];
      for (final d in snap.docs) {
        final line = ChatLine.fromDoc(d);
        if (line.encrypted &&
            line.nonce.isNotEmpty &&
            !line.deleted &&
            line.text.startsWith('v6:')) {
          String decrypted = '[Encrypted message — key unavailable]';
          try {
            final peerUid = line.senderId == myUid
                ? ((d.data()['recipientId'] as String?) ?? '')
                : line.senderId;
            if (peerUid.isNotEmpty) {
              if (!peerKeyCache.containsKey(peerUid)) {
                final kDoc =
                    await _db.collection('e2ee_keys').doc(peerUid).get();
                peerKeyCache[peerUid] =
                    kDoc.data()?['publicKeyBase64'] as String?;
              }
              final peerB64 = peerKeyCache[peerUid];
              if (peerB64 != null && peerB64.isNotEmpty) {
                final shared = await e2ee.deriveConversationSecret(
                  peerPublicKeyBase64: peerB64,
                  contextInfo: 'gmcs-dm-$conversationId',
                );
                decrypted = await e2ee.decryptMessage(
                  envelope: line.text,
                  sharedKey: shared,
                );
              }
            }
          } catch (_) {
            decrypted = '[Encrypted message — key mismatch]';
          }
          out.add(
            ChatLine(
              id: line.id,
              senderId: line.senderId,
              senderName: line.senderName,
              senderStreak: line.senderStreak,
              text: decrypted,
              createdAt: line.createdAt,
              replyToId: line.replyToId,
              replyToText: line.replyToText,
              replyToName: line.replyToName,
              reactions: line.reactions,
              mediaUrl: line.mediaUrl,
              mediaType: line.mediaType,
              viewOnce: line.viewOnce,
              viewedBy: line.viewedBy,
              audioDurationMs: line.audioDurationMs,
              editedAt: line.editedAt,
              deleted: line.deleted,
              encrypted: true,
              nonce: line.nonce,
            ),
          );
        } else {
          out.add(line);
        }
      }
      return out.reversed.toList();
    });
  }

  Rows<Report> reportsStream() => _db
      .collection('reports')
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots()
      .map((snap) => snap.docs.map(Report.fromDoc).toList());

  Rows<AuditEntry> auditLogsStream() => _db
      .collection('auditLogs')
      .orderBy('createdAt', descending: true)
      .limit(40)
      .snapshots()
      .map((snap) => snap.docs.map(AuditEntry.fromDoc).toList());

  Stream<CampusStats> statsStream() => _db
      .collection('stats')
      .doc('overview')
      .snapshots()
      .map((s) => CampusStats.fromMap(s.data() ?? const <String, dynamic>{}));

  // ---- Typing Indicators -------------------------------------------------

  CollectionReference<Map<String, dynamic>> _typingCol(String scopePath) =>
      _db.doc(scopePath).collection('typing');

  Rows<TypingUser> typingStream(String scopePath) {
    final myId = uid;
    return _typingCol(scopePath).snapshots().map((snap) {
      final now = DateTime.now();
      return snap.docs
          .map((d) {
            final m = d.data();
            final until = m['until'];
            return TypingUser(
              d.id,
              (m['fakeName'] as String?) ?? '',
              until is Timestamp ? until.toDate() : DateTime(2000),
            );
          })
          .where((t) => t.uid != myId && t.until.isAfter(now))
          .toList();
    });
  }

  Future<void> setTyping(String scopePath, Profile me, bool typing) async {
    final ref = _typingCol(scopePath).doc(me.uid);
    if (!typing) {
      _typingLastSent.remove(scopePath);
      try {
        await ref.delete();
      } catch (_) {}
      return;
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final last = _typingLastSent[scopePath] ?? 0;
    if (nowMs - last < 2500) return;
    _typingLastSent[scopePath] = nowMs;
    try {
      await ref.set({
        'fakeName': me.fakeName,
        'until': Timestamp.fromDate(
          DateTime.now().add(
            const Duration(seconds: AppConstants.typingTtlSeconds),
          ),
        ),
      });
    } catch (_) {}
  }

  // ---- Reactions, Relates, Edit/Unsend & View-Once -----------------------

  Future<void> toggleRoomReaction(
    String room,
    String messageId,
    String emoji,
  ) =>
      _toggleReaction(_room(room).collection('messages').doc(messageId), emoji);

  Future<void> toggleChitchatReaction(String messageId, String emoji) =>
      toggleRoomReaction('chitchats', messageId, emoji);

  Future<void> toggleDmReaction(
    String conversationId,
    String messageId,
    String emoji,
  ) =>
      _toggleReaction(
        _db
            .collection('conversations')
            .doc(conversationId)
            .collection('messages')
            .doc(messageId),
        emoji,
      );

  Future<void> togglePostReaction(String postId, String emoji) =>
      _toggleReaction(_posts().doc(postId), emoji);

  Future<void> toggleReplyReaction(
    String postId,
    String replyId,
    String emoji,
  ) =>
      _toggleReaction(
        _posts().doc(postId).collection('replies').doc(replyId),
        emoji,
      );

  Future<void> markMediaViewed({
    required String scope,
    required String messageId,
    String conversationId = '',
  }) async {
    final id = uid;
    if (id == null) return;
    final ref = scope == 'dm'
        ? _db
            .collection('conversations')
            .doc(conversationId)
            .collection('messages')
            .doc(messageId)
        : _room(scope).collection('messages').doc(messageId);
    await ref.update({
      'viewedBy': FieldValue.arrayUnion([id]),
    });
  }

  Future<void> editMessage({
    required String scope,
    required String messageId,
    required String newText,
    String conversationId = '',
  }) async {
    final text = normalizeUserText(newText, AppConstants.maxChatLength);
    final ref = scope == 'dm'
        ? _db
            .collection('conversations')
            .doc(conversationId)
            .collection('messages')
            .doc(messageId)
        : _room(scope).collection('messages').doc(messageId);
    await ref.update({'text': text, 'editedAt': FieldValue.serverTimestamp()});
  }

  Future<void> unsendMessage({
    required String scope,
    required String messageId,
    String conversationId = '',
  }) async {
    final ref = scope == 'dm'
        ? _db
            .collection('conversations')
            .doc(conversationId)
            .collection('messages')
            .doc(messageId)
        : _room(scope).collection('messages').doc(messageId);
    await ref.update({'deleted': true, 'text': '', 'mediaUrl': ''});
  }

  Future<void> _toggleReaction(
    DocumentReference<Map<String, dynamic>> ref,
    String emoji,
  ) async {
    final id = uid;
    if (id == null) return;
    if (!AppConstants.quickReactions.contains(emoji)) return;

    await _db.runTransaction<void>((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      final raw = snap.data()?['reactions'];
      final map = <String, List<String>>{};
      if (raw is Map) {
        raw.forEach((k, v) {
          if (k is String && v is List) {
            map[k] = v.whereType<String>().toList();
          }
        });
      }
      final list = List<String>.from(map[emoji] ?? const <String>[]);
      if (list.contains(id)) {
        list.remove(id);
      } else {
        list.add(id);
      }
      if (list.isEmpty) {
        map.remove(emoji);
      } else {
        map[emoji] = list;
      }
      tx.update(ref, {'reactions': map});
    });
  }

  Future<bool> hasRelated(String postId) async {
    final id = uid;
    if (id == null) return false;
    final snap = await _posts().doc(postId).collection('relates').doc(id).get();
    return snap.exists;
  }

  Future<bool> toggleRelate(String postId) async {
    final id = uid;
    if (id == null) return false;
    final postRef = _posts().doc(postId);
    final relateRef = postRef.collection('relates').doc(id);
    return _db.runTransaction<bool>((tx) async {
      final postSnap = await tx.get(postRef);
      if (!postSnap.exists) return false;
      final relateSnap = await tx.get(relateRef);
      final current = (postSnap.data()?['relateCount'] as num?)?.toInt() ?? 0;
      if (relateSnap.exists) {
        tx.delete(relateRef);
        tx.update(postRef, {'relateCount': current > 0 ? current - 1 : 0});
        return false;
      } else {
        tx.set(relateRef, {'at': FieldValue.serverTimestamp()});
        tx.update(postRef, {'relateCount': current + 1});
        return true;
      }
    });
  }

  // ---- Read markers ------------------------------------------------------

  Future<void> markRoomOpened(String room) async {
    final id = uid;
    if (id == null) return;
    final open =
        room == 'chitchats' ? 'lastOpenChitchat' : 'lastOpenConfessions';
    final latch = room == 'chitchats' ? 'latchChitchat' : 'latchConfessions';
    try {
      await _user(id)
          .update({open: FieldValue.serverTimestamp(), latch: false});
    } catch (_) {}
  }

  Future<void> markDmRead(String otherUid) async {
    final id = uid;
    if (id == null) return;
    try {
      await _inbox(id, otherUid).update({'unread': 0});
    } catch (_) {}
  }

  // ---- Sending -----------------------------------------------------------

  Future<void> sendRoomMessage(
    String room,
    Profile me,
    String raw, {
    ReplyDraft? reply,
    MediaPayload? media,
    String? messageId,
  }) =>
      _paced('room_$room', 1000, () async {
        final text = media != null && raw.trim().isEmpty
            ? ''
            : normalizeUserText(raw, AppConstants.maxChatLength);
        final payload = <String, dynamic>{
          'senderId': me.uid,
          'senderName': me.fakeName,
          'senderStreak': me.streakDays,
          'text': text,
          'createdAt': FieldValue.serverTimestamp(),
        };
        if (reply != null) {
          payload['replyToId'] = reply.messageId;
          payload['replyToName'] = reply.senderName;
          payload['replyToText'] = reply.previewText.length >
                  AppConstants.maxReplySnippetLength
              ? '${reply.previewText.substring(0, AppConstants.maxReplySnippetLength)}…'
              : reply.previewText;
        }
        if (media != null) {
          payload['mediaUrl'] = media.url;
          if (media.mediaPath.isNotEmpty) {
            payload['mediaPath'] = media.mediaPath;
          }
          payload['mediaType'] = media.type;
          payload['viewOnce'] = media.viewOnce;
          payload['viewedBy'] = <String>[];
          payload['audioDurationMs'] = media.audioDurationMs;
        }
        final batch = _db.batch();
        batch.set(
          _room(room).collection('messages').doc(messageId),
          payload,
        );
        batch.set(
          _room(room),
          {'updatedAt': FieldValue.serverTimestamp(), 'updatedBy': me.uid},
          SetOptions(merge: true),
        );
        batch.update(
          _user(me.uid),
          {'lastChitchatAt': FieldValue.serverTimestamp()},
        );
        await batch.commit();
        unawaited(setTyping('rooms/$room', me, false));
      });

  Future<void> sendChitchat(
    Profile me,
    String raw, {
    ReplyDraft? reply,
    MediaPayload? media,
    String? messageId,
  }) =>
      sendRoomMessage(
        'chitchats',
        me,
        raw,
        reply: reply,
        media: media,
        messageId: messageId,
      );

  Future<void> sendAfterHours(
    Profile me,
    String raw, {
    ReplyDraft? reply,
    MediaPayload? media,
    String? messageId,
  }) =>
      sendRoomMessage(
        'after_hours',
        me,
        raw,
        reply: reply,
        media: media,
        messageId: messageId,
      );

  Future<void> sendPost(Profile me, String raw, {String tag = 'all'}) =>
      _paced('post', 5000, () async {
        final text = normalizeUserText(raw, AppConstants.maxPostLength);
        final post = _posts().doc();
        final data = <String, dynamic>{
          'text': text,
          'tag': tag,
          'replyCount': 0,
          'relateCount': 0,
          'createdAt': FieldValue.serverTimestamp(),
        };
        final batch = _db.batch();
        batch.set(post, data);
        batch.set(_db.collection('authors').doc(post.id), {
          'authorId': me.uid,
          'fakeName': me.fakeName,
        });
        batch.set(
          _user(me.uid)
              .collection('mine')
              .doc('posts')
              .collection('ids')
              .doc(post.id),
          {'ok': true},
        );
        batch.set(
          _room('confessions'),
          {'updatedAt': FieldValue.serverTimestamp(), 'updatedBy': me.uid},
          SetOptions(merge: true),
        );
        batch.update(
          _user(me.uid),
          {'lastPostAt': FieldValue.serverTimestamp()},
        );
        await batch.commit();
      });

  Future<void> sendReply(Profile me, String postId, String raw) =>
      _paced('reply', 2000, () async {
        final text = normalizeUserText(raw, AppConstants.maxReplyLength);
        final post = _posts().doc(postId);
        final reply = post.collection('replies').doc();
        final data = <String, dynamic>{
          'text': text,
          'createdAt': FieldValue.serverTimestamp(),
        };
        final batch = _db.batch();
        batch.set(reply, data);
        batch.set(_db.collection('replyAuthors').doc(reply.id), {
          'authorId': me.uid,
          'fakeName': me.fakeName,
          'postId': postId,
        });
        batch.set(
          _user(me.uid)
              .collection('mine')
              .doc('replies')
              .collection('ids')
              .doc(reply.id),
          {'postId': postId},
        );
        batch.update(post, {'replyCount': FieldValue.increment(1)});
        batch.set(
          _room('confessions'),
          {'updatedAt': FieldValue.serverTimestamp(), 'updatedBy': me.uid},
          SetOptions(merge: true),
        );
        batch.update(
          _user(me.uid),
          {'lastReplyAt': FieldValue.serverTimestamp()},
        );
        await batch.commit();
      });

  /// Creates the conversation document before the first media upload so Storage
  /// rules can verify membership on `media/dm/{cid}/{uid}/...`.
  Future<String> ensureConversation(
    Profile me,
    String otherUid,
    String otherName,
  ) async {
    if (otherUid == me.uid) throw const CampusException("That's you.");
    final mine = await _inbox(me.uid, otherUid).get();
    final md = mine.data() ?? const <String, dynamic>{};
    if (md['blocked'] == true) {
      throw const CampusException("You can't message this person.");
    }
    final gen = (md['gen'] as num?)?.toInt() ?? 0;
    final existing = (md['conversationId'] as String?) ?? '';
    final cid = existing.isEmpty ? _pairId(me.uid, otherUid, gen) : existing;
    final conv = _db.collection('conversations').doc(cid);
    final snap = await conv.get();
    if (!snap.exists) {
      await conv.set({
        'members': [me.uid, otherUid]..sort(),
        'gen': gen,
      });
    }
    if (existing.isEmpty) {
      await _inbox(me.uid, otherUid).set(
        {
          'fakeName': otherName,
          'lastText': '',
          'lastAt': FieldValue.serverTimestamp(),
          'unread': 0,
          'conversationId': cid,
          'gen': gen,
          'blocked': false,
        },
        SetOptions(merge: true),
      );
    }
    return cid;
  }

  Future<void> sendDm(
    Profile me,
    String otherUid,
    String otherName,
    String raw, {
    ReplyDraft? reply,
    MediaPayload? media,
    bool encrypt = true,
    String? messageId,
  }) =>
      _paced('dm-$otherUid', 1000, () async {
        final text = media != null && raw.trim().isEmpty
            ? ''
            : normalizeUserText(raw, AppConstants.maxChatLength);
        if (otherUid == me.uid) throw const CampusException("That's you.");
        final mine = await _inbox(me.uid, otherUid).get();
        final md = mine.data() ?? const <String, dynamic>{};
        if (md['blocked'] == true) {
          throw const CampusException("You can't message this person.");
        }
        final gen = (md['gen'] as num?)?.toInt() ?? 0;
        final existing = (md['conversationId'] as String?) ?? '';
        final creating = existing.isEmpty;
        final cid = creating ? _pairId(me.uid, otherUid, gen) : existing;
        try {
          await _commitDm(
            me,
            otherUid,
            otherName,
            text,
            cid,
            gen,
            creating,
            reply: reply,
            media: media,
            encrypt: encrypt,
            messageId: messageId,
          );
        } on FirebaseException catch (e) {
          if (!creating || e.code != 'permission-denied') rethrow;
          final exists =
              (await _db.collection('conversations').doc(cid).get()).exists;
          if (!exists) rethrow;
          await _commitDm(
            me,
            otherUid,
            otherName,
            text,
            cid,
            gen,
            false,
            reply: reply,
            media: media,
            encrypt: encrypt,
            messageId: messageId,
          );
        }
        unawaited(setTyping('conversations/$cid', me, false));
      });

  Future<void> _commitDm(
    Profile me,
    String otherUid,
    String otherName,
    String text,
    String cid,
    int gen,
    bool creating, {
    ReplyDraft? reply,
    MediaPayload? media,
    bool encrypt = true,
    String? messageId,
  }) async {
    final batch = _db.batch();
    final conv = _db.collection('conversations').doc(cid);
    if (creating) {
      batch.set(conv, {
        'members': [me.uid, otherUid]..sort(),
        'gen': gen,
      });
    }

    var storedText = text;
    var nonce = '';
    var isEncrypted = false;
    if (encrypt && text.isNotEmpty) {
      final e2ee = E2eeX25519Service(firestore: _db);
      final peerKeySnap = await _db.collection('e2ee_keys').doc(otherUid).get();
      final peerKeyB64 = peerKeySnap.data()?['publicKeyBase64'] as String?;
      if (peerKeyB64 != null && peerKeyB64.isNotEmpty) {
        final shared = await e2ee.deriveConversationSecret(
          publishForUid: me.uid,
          peerPublicKeyBase64: peerKeyB64,
          contextInfo: 'gmcs-dm-$cid',
        );
        storedText =
            await e2ee.encryptMessage(plaintext: text, sharedKey: shared);
        nonce = 'x25519-v6';
        isEncrypted = true;
      }
    }

    final payload = <String, dynamic>{
      'senderId': me.uid,
      'senderName': me.fakeName,
      'recipientId': otherUid,
      'text': storedText,
      'createdAt': FieldValue.serverTimestamp(),
    };
    if (isEncrypted) {
      payload['encrypted'] = true;
      payload['nonce'] = nonce;
    }
    if (reply != null) {
      payload['replyToId'] = reply.messageId;
      payload['replyToName'] = reply.senderName;
      payload['replyToText'] = reply.previewText.length >
              AppConstants.maxReplySnippetLength
          ? '${reply.previewText.substring(0, AppConstants.maxReplySnippetLength)}…'
          : reply.previewText;
    }
    if (media != null) {
      payload['mediaUrl'] = media.url;
      if (media.mediaPath.isNotEmpty) payload['mediaPath'] = media.mediaPath;
      payload['mediaType'] = media.type;
      payload['viewOnce'] = media.viewOnce;
      payload['viewedBy'] = <String>[];
      payload['audioDurationMs'] = media.audioDurationMs;
    }
    final convSnap = creating ? null : await conv.get();
    final burnName = convSnap?.data()?['burnPolicy'] as String?;
    if (burnName != null && burnName != 'off') {
      final policy = DmBurnPolicy.fromName(burnName);
      final expiresAt = policy.computeExpiresAt(DateTime.now());
      if (expiresAt != null) {
        payload['burnPolicy'] = policy.name;
        payload['expiresAt'] = Timestamp.fromDate(expiresAt);
      }
    }
    batch.set(conv.collection('messages').doc(messageId), payload);

    final snippetSource = isEncrypted
        ? '🔒 Encrypted message'
        : text.isNotEmpty
            ? text
            : (media?.type == 'voice'
                ? '🎤 Voice note'
                : (media?.viewOnce == true
                    ? '📷 View-once photo'
                    : '📷 Photo'));
    final last = snippetSource.length > AppConstants.maxInboxSnippetLength
        ? snippetSource.substring(0, AppConstants.maxInboxSnippetLength)
        : snippetSource;

    batch.set(
      _inbox(me.uid, otherUid),
      {
        'fakeName': otherName,
        'lastText': last,
        'lastAt': FieldValue.serverTimestamp(),
        'unread': 0,
        'conversationId': cid,
        'gen': gen,
        'blocked': false,
      },
      SetOptions(merge: true),
    );

    batch.update(_user(me.uid), {'lastDmAt': FieldValue.serverTimestamp()});
    await batch.commit();
  }

  // ---- Blocking, Reports & Pro Owner Tools -------------------------------

  Future<void> block(Profile me, String otherUid, String otherName) async {
    if (otherUid == me.uid) return;
    final batch = _db.batch();
    batch.set(_hide(me.uid, otherUid), {
      'until': farFuture,
      'fakeName': otherName,
      'blockedBy': me.uid,
    });
    batch.set(_hide(otherUid, me.uid), {
      'until': farFuture,
      'fakeName': me.fakeName,
      'blockedBy': me.uid,
    });
    batch.set(
      _inbox(me.uid, otherUid),
      {'blocked': true, 'fakeName': otherName},
      SetOptions(merge: true),
    );
    // Other party's inbox is synced server-side by onHideWriteSyncInbox
    await batch.commit();
  }

  Future<void> unblock(Profile me, String otherUid) async {
    // Must be strictly before request.time. Timestamp.now() is often a few
    // seconds ahead of the server, which leaves the hide "active" and makes
    // the inbox rule reject blocked:false — the whole batch then fails.
    final past = Timestamp.fromDate(
      DateTime.now().toUtc().subtract(const Duration(days: 1)),
    );
    final mine = await _inbox(me.uid, otherUid).get();
    final md = mine.data() ?? const <String, dynamic>{};
    final gen = (md['gen'] as num?)?.toInt() ?? 0;
    final hadChat = ((md['conversationId'] as String?) ?? '').isNotEmpty;
    final nextGen = hadChat ? gen + 1 : gen;
    final clear = {
      'blocked': false,
      'conversationId': '',
      'lastText': '',
      'unread': 0,
      'gen': nextGen,
    };
    final batch = _db.batch();
    batch.set(
      _hide(me.uid, otherUid),
      {'until': past, 'blockedBy': me.uid},
      SetOptions(merge: true),
    );
    batch.set(
      _hide(otherUid, me.uid),
      {'until': past, 'blockedBy': me.uid},
      SetOptions(merge: true),
    );
    batch.set(_inbox(me.uid, otherUid), clear, SetOptions(merge: true));
    await batch.commit();
  }

  Future<void> report({
    required String kind,
    required String targetId,
    String postId = '',
    required String preview,
  }) async {
    final id = uid;
    if (id == null) return;
    final p = preview.length > AppConstants.maxReportPreviewLength
        ? preview.substring(0, AppConstants.maxReportPreviewLength)
        : preview;
    final batch = _db.batch();
    batch.set(_db.collection('reports').doc(), {
      'kind': kind,
      'targetId': targetId,
      'postId': postId,
      'preview': p,
      'reporterId': id,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(_user(id), {'lastReportAt': FieldValue.serverTimestamp()});
    await batch.commit();
  }

  Future<void> dismissReport(String id) =>
      _db.collection('reports').doc(id).delete();

  Future<void> _logAudit(
    String action,
    String targetUid,
    String targetName,
    String detail,
  ) async {
    if (!isOwner) return;
    try {
      await _db.collection('auditLogs').add({
        'action': action,
        'targetUid': targetUid,
        'targetName': targetName,
        'detail': detail,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  Future<Author?> authorOfPost(String postId) => _author('authors', postId);
  Future<Author?> authorOfReply(String replyId) =>
      _author('replyAuthors', replyId);

  Future<Author?> _author(String col, String id) async {
    try {
      final d = await _db.collection(col).doc(id).get();
      if (!d.exists) return null;
      final m = d.data()!;
      return Author(
        (m['authorId'] as String?) ?? '',
        (m['fakeName'] as String?) ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> deleteChitchat(String id) async {
    await _room('chitchats').collection('messages').doc(id).delete();
    await _logAudit('DELETE_CHITCHAT', id, '', 'Removed chitchat message');
  }

  Future<void> deletePoll(String id) async {
    await _db.collection('polls').doc(id).delete();
    await _logAudit('DELETE_POLL', id, '', 'Removed campus poll');
  }

  Future<void> deletePost(String id) async {
    final batch = _db.batch();
    batch.delete(_posts().doc(id));
    batch.delete(_db.collection('authors').doc(id));
    await batch.commit();
    await _logAudit('DELETE_POST', id, '', 'Removed confession post');
  }

  Future<void> deleteReply(String postId, String replyId) async {
    final post = _posts().doc(postId);
    final snap = await post.get();
    final count = (snap.data()?['replyCount'] as num?)?.toInt() ?? 0;
    final batch = _db.batch();
    batch.delete(post.collection('replies').doc(replyId));
    batch.delete(_db.collection('replyAuthors').doc(replyId));
    if (count > 0) batch.update(post, {'replyCount': count - 1});
    await batch.commit();
    await _logAudit('DELETE_REPLY', replyId, '', 'Removed reply on $postId');
  }

  Future<void> deleteDm(String conversationId, String messageId) async {
    await _db
        .collection('conversations')
        .doc(conversationId)
        .collection('messages')
        .doc(messageId)
        .delete();
    await _logAudit(
      'DELETE_DM',
      messageId,
      '',
      'Removed DM in $conversationId',
    );
  }

  Future<void> ban(String otherUid, {String fakeName = ''}) async {
    if (otherUid == uid) {
      throw const CampusException("You can't ban yourself.");
    }
    if (otherUid.isEmpty) return;
    await _user(otherUid).update({'banned': true});
    await _logAudit('BAN', otherUid, fakeName, 'Banned user');
  }

  Future<void> unban(String otherUid, {String fakeName = ''}) async {
    await _user(otherUid).update({'banned': false});
    await _logAudit('UNBAN', otherUid, fakeName, 'Unbanned user');
  }

  Future<void> muteUser(
    String otherUid,
    Duration duration, {
    String fakeName = '',
  }) async {
    if (otherUid == uid) {
      throw const CampusException("You can't mute yourself.");
    }
    final until = Timestamp.fromDate(DateTime.now().add(duration));
    await _user(otherUid).update({'mutedUntil': until});
    await _logAudit(
      'MUTE',
      otherUid,
      fakeName,
      'Muted for ${duration.inHours}h',
    );
  }

  Future<void> clearMute(String otherUid, {String fakeName = ''}) async {
    await _user(otherUid).update({'mutedUntil': null});
    await _logAudit('UNMUTE', otherUid, fakeName, 'Cleared mute');
  }

  Future<void> setShadowBan(
    String otherUid,
    bool enabled, {
    String fakeName = '',
  }) async {
    if (otherUid == uid) {
      throw const CampusException("You can't shadow-ban yourself.");
    }
    await _user(otherUid).update({'shadowBanned': enabled});
    await _logAudit(
      enabled ? 'SHADOW_BAN' : 'SHADOW_UNBAN',
      otherUid,
      fakeName,
      enabled ? 'Enabled shadow-ban' : 'Removed shadow-ban',
    );
  }

  Future<String> phoneOf(String otherUid) async {
    try {
      final d = await _db.collection('private').doc(otherUid).get();
      return (d.data()?['phone'] as String?) ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> _paced(
    String key,
    int ms,
    Future<void> Function() block,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now < (_nextAt[key] ?? 0)) {
      throw const CampusException('Slow down a second.');
    }
    _nextAt[key] = now + ms;
    try {
      await block();
    } catch (_) {
      _nextAt.remove(key);
      rethrow;
    }
  }
}

String _pairId(String a, String b, int gen) {
  final ids = [a, b]..sort();
  return '${ids.join('_')}_$gen';
}

String _tokenKey(String token) {
  final digest = sha256.convert(utf8.encode(token)).toString();
  return digest.substring(0, 40);
}
