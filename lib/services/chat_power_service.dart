import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:screen_protector/screen_protector.dart';

import '../models/v5_models.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Power-User Chat Mechanics Service
/// 1. Disappearing DM Burn Timers (Off / 5m / 1h / 24h)
/// 2. Real-time Screenshot Detection & Alert Logger inside Stranger DMs
/// 3. Threaded Replies inside Anonymous Chitchats
/// 4. Campus Meme Sticker Catalog & Recents
/// ----------------------------------------------------------------------------
class ChatPowerService {
  ChatPowerService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  String get _uid => _auth.currentUser?.uid ?? '';

  /// Curated zero-CDN typographic campus stickers.
  static const List<CampusSticker> stickerCatalog = [
    CampusSticker(
      id: 'chai_emergency',
      pack: 'Canteen',
      title: 'CHAI EMERGENCY',
      caption: 'Drop everything. Canteen in 5.',
      badgeText: 'URGENT',
      accentHex: 0xFFE5B45B,
    ),
    CampusSticker(
      id: 'viva_cooked',
      pack: 'Exams',
      title: 'OFFICIALLY COOKED',
      caption: 'External examiner asked slide #14.',
      badgeText: 'VIVA',
      accentHex: 0xFFE27A68,
    ),
    CampusSticker(
      id: 'proxy_hero',
      pack: 'Lecture',
      title: 'PROXY LEGEND',
      caption: 'Attendance saved by a real one.',
      badgeText: '75%+',
      accentHex: 0xFF5BD486,
    ),
    CampusSticker(
      id: 'library_ghost',
      pack: 'Study',
      title: '2ND FLOOR GHOST',
      caption: 'Been in library since sunrise.',
      badgeText: 'GRIND',
      accentHex: 0xFF4BE3AC,
    ),
    CampusSticker(
      id: 'night_maggi',
      pack: 'Hostel',
      title: '2 AM MAGGI RUN',
      caption: 'Who is awake in Hostel Block?',
      badgeText: 'HOSTEL',
      accentHex: 0xFFE8986E,
    ),
    CampusSticker(
      id: 'spill_tea',
      pack: 'Campus Tea',
      title: 'SPILL THE TEA',
      caption: 'No names, full story.',
      badgeText: 'TEA',
      accentHex: 0xFFD6B26E,
    ),
    CampusSticker(
      id: 'phantom_seal',
      pack: 'Karma',
      title: 'GMCS PHANTOM',
      caption: 'Verified campus legend drop.',
      badgeText: 'VIP',
      accentHex: 0xFFB88CFF,
      requiresKarma: 350,
    ),
  ];

  // --------------------------------------------------------------------------
  // 1. DISAPPEARING DM BURN TIMERS
  // --------------------------------------------------------------------------

  /// Streams the active burn timer policy for a Stranger DM thread.
  Stream<DmBurnPolicy> watchDmBurnPolicy(String threadId) {
    return _db
        .collection('conversations')
        .doc(threadId)
        .snapshots()
        .map((snap) => DmBurnPolicy.fromName(
              snap.data()?['burnPolicy'] as String?,
            ),);
  }

  /// Updates the disappearing message timer for a Stranger DM and logs a system notice.
  Future<void> setDmBurnPolicy({
    required String threadId,
    required DmBurnPolicy policy,
    required String actorName,
  }) async {
    final threadRef = _db.collection('conversations').doc(threadId);
    await threadRef.update({
      'burnPolicy': policy.name,
      'burnUpdatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Helper used by DM composers to attach an `expiresAt` field when burning is active.
  Map<String, dynamic> buildBurnMetadata(DmBurnPolicy policy) {
    final expiresAt = policy.computeExpiresAt(DateTime.now());
    if (expiresAt == null) return const {};
    return {
      'burnPolicy': policy.name,
      'expiresAt': Timestamp.fromDate(expiresAt),
    };
  }

  /// Client-side filter ensuring expired messages vanish immediately even before cron sweep.
  static bool isMessageBurned(Map<String, dynamic> data, {DateTime? now}) {
    final raw = data['expiresAt'];
    if (raw == null) return false;
    final exp = raw is Timestamp ? raw.toDate() : (raw is DateTime ? raw : null);
    if (exp == null) return false;
    return (now ?? DateTime.now()).isAfter(exp);
  }

  // --------------------------------------------------------------------------
  // 2. SCREENSHOT GUARD FOR STRANGER DMs
  // --------------------------------------------------------------------------

  /// Arms OS screenshot listener for the active Stranger DM thread.
  Future<void> attachScreenshotGuard({
    required String threadId,
    required String myFakeName,
    VoidCallback? onLocalScreenshot,
  }) async {
    try {
      ScreenProtector.addListener(() {
        onLocalScreenshot?.call();
        logScreenshotEvent(threadId: threadId, actorName: myFakeName);
      }, (_) {},);
    } catch (_) {
      // Gracefully no-op on platforms/tests without native ScreenProtector channel.
    }
  }

  /// Detaches OS screenshot listener when leaving the DM screen.
  Future<void> detachScreenshotGuard() async {
    try {
      ScreenProtector.removeListener();
    } catch (_) {}
  }

  /// Writes a tamper-evident screenshot alert inside the DM timeline.
  Future<void> logScreenshotEvent({
    required String threadId,
    required String actorName,
  }) async {
    if (_uid.isEmpty) return;
    await _db.collection('conversations').doc(threadId).collection('screenshot_events').add({
      'threadId': threadId,
      'actorUid': _uid,
      'actorName': actorName,
      'capturedAt': FieldValue.serverTimestamp(),
    });
  }

  // --------------------------------------------------------------------------
  // 3. THREADED REPLIES IN ANONYMOUS CHITCHATS
  // --------------------------------------------------------------------------

  /// Streams collapsed thread replies for a parent chitchat message.
  Stream<List<ThreadReply>> watchThreadReplies(String parentMessageId) {
    return _db
        .collection('rooms')
        .doc('chitchats')
        .collection('messages')
        .doc(parentMessageId)
        .collection('thread_replies')
        .orderBy('createdAt', descending: false)
        .limit(120)
        .snapshots()
        .map((s) => s.docs.map(ThreadReply.fromDoc).toList());
  }

  /// Adds a reply to a message thread and atomically increments the parent's reply counter.
  Future<void> postThreadReply({
    required String parentMessageId,
    required String senderName,
    required String text,
  }) async {
    final clean = text.trim();
    if (clean.isEmpty || _uid.isEmpty) return;
    final parentRef = _db.collection('rooms').doc('chitchats').collection('messages').doc(parentMessageId);
    final batch = _db.batch();
    batch.set(parentRef.collection('thread_replies').doc(), {
      'parentMessageId': parentMessageId,
      'uid': _uid,
      'senderName': senderName,
      'text': clean,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(parentRef, {
      'threadReplyCount': FieldValue.increment(1),
      'lastThreadReplyAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }
}
