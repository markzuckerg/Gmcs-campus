import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/v5_models.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Viral Social Loops Service
/// 1. Double-Opt-In Crush Radar (zero-knowledge salted SHA-256 commitments)
/// 2. Anonymous Spot Check-Ins (2-hour TTL, zero GPS)
/// 3. Pop-Up 24h Rooms (auto-expiring student-created rooms)
/// ----------------------------------------------------------------------------
class ViralLoopsService {
  ViralLoopsService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    FirebaseFunctions? functions,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _functions = functions ??
            FirebaseFunctions.instanceFor(region: 'asia-south1');

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final FirebaseFunctions _functions;

  static const int maxActiveCrushes = 3;
  static const Duration checkinTtl = Duration(hours: 2);
  static const Duration popupRoomTtl = Duration(hours: 24);
  static const String _crushSalt = 'gmcs_campus_v5_crush_radar_salt_2026';

  /// Curated real GMCS campus spots (no GPS required).
  static const List<CampusSpot> campusSpots = [
    CampusSpot(
      id: 'canteen',
      name: 'Central Canteen',
      zone: 'Ground Block',
      tagline: 'Masala chai, samosas & post-lecture debriefs',
      accentHex: 0xFFE5B45B,
      iconCode: 'CHAI',
    ),
    CampusSpot(
      id: 'library',
      name: 'Central Library',
      zone: '2nd Floor Quiet Wing',
      tagline: 'Exam grind, notes swap & silent solidarity',
      accentHex: 0xFF4BE3AC,
      iconCode: 'BOOK',
    ),
    CampusSpot(
      id: 'night_mess',
      name: 'Night Mess',
      zone: 'Hostel Complex',
      tagline: 'Midnight maggi runs & late-night gossip',
      accentHex: 0xFFE8986E,
      iconCode: 'MOON',
    ),
    CampusSpot(
      id: 'hostel_lawn',
      name: 'Hostel Lawn',
      zone: 'Main Courtyard',
      tagline: 'Guitar circles, breeze & evening walks',
      accentHex: 0xFF5BD486,
      iconCode: 'LAWN',
    ),
    CampusSpot(
      id: 'anatomy_block',
      name: 'Anatomy & Dissection',
      zone: 'Pre-Clinical Wing',
      tagline: 'Viva prep & histology slide survivors',
      accentHex: 0xFFE27A68,
      iconCode: 'LABS',
    ),
    CampusSpot(
      id: 'auditorium',
      name: 'Main Auditorium',
      zone: 'Cultural Hub',
      tagline: 'Fest rehearsals, seminars & front-row drama',
      accentHex: 0xFFD6B26E,
      iconCode: 'STGE',
    ),
    CampusSpot(
      id: 'hospital_corridor',
      name: 'Clinical Wards',
      zone: 'Teaching Hospital',
      tagline: 'Postings, rounds & intern coffee breaks',
      accentHex: 0xFF7BB7E8,
      iconCode: 'WARD',
    ),
    CampusSpot(
      id: 'sports_ground',
      name: 'Sports Ground',
      zone: 'East Campus',
      tagline: 'Evening cricket, badminton & post-match hangs',
      accentHex: 0xFFA4E06C,
      iconCode: 'PLAY',
    ),
  ];

  static const List<String> spotVibeChips = [
    'Studying',
    'Chai break',
    'Procrastinating',
    'Viva panic',
    'Vibing solo',
    'Looking for company',
  ];

  static const List<String> popupTopicTags = [
    'Exam Panic',
    'Hostel Life',
    'Fest & Events',
    'Clinical Postings',
    'Late Night Rant',
    'Memes',
  ];

  String get _uid => _auth.currentUser?.uid ?? '';

  // --------------------------------------------------------------------------
  // 1. DOUBLE-OPT-IN CRUSH RADAR
  // --------------------------------------------------------------------------

  /// Deterministic normalized commitment hash for a locked fake name.
  static String hashFakeName(String fakeName) {
    final normalized = fakeName.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    final bytes = utf8.encode('$_crushSalt::$normalized');
    return sha256.convert(bytes).toString();
  }

  /// Masks a fake name into a subtle private hint shown only to the sender
  /// (e.g., "Night Owl" -> "Ni***wl") so even shoulder-surfing stays private.
  static String maskHint(String fakeName) {
    final clean = fakeName.trim();
    if (clean.length <= 3) return '${clean[0]}**';
    return '${clean.substring(0, 2)}***${clean.substring(clean.length - 2)}';
  }

  /// Watches the current student's active secret crush slots.
  Stream<List<CrushEntry>> watchMyCrushes() {
    if (_uid.isEmpty) return const Stream.empty();
    return _db
        .collection('users')
        .doc(_uid)
        .collection('crushes')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(CrushEntry.fromDoc).toList());
  }

  /// Watches mutual crush matches involving the current student.
  Stream<List<CrushMatch>> watchMyMatches() {
    if (_uid.isEmpty) return const Stream.empty();
    return _db
        .collection('crush_matches')
        .where('uids', arrayContains: _uid)
        .orderBy('matchedAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(CrushMatch.fromDoc).toList());
  }

  /// Submits a secret crush commitment via Cloud Function.
  /// Returns true if it immediately triggered a mutual match.
  Future<bool> submitCrush({
    required String myFakeName,
    required String targetFakeName,
  }) async {
    final cleanTarget = targetFakeName.trim();
    if (cleanTarget.length < 2) {
      throw ArgumentError('Enter a valid campus fake name.');
    }
    if (cleanTarget.toLowerCase() == myFakeName.trim().toLowerCase()) {
      throw ArgumentError('You cannot put your own fake name on Crush Radar.');
    }

    final existing = await _db
        .collection('users')
        .doc(_uid)
        .collection('crushes')
        .get();
    if (existing.docs.length >= maxActiveCrushes) {
      throw StateError(
        'All $maxActiveCrushes crush slots are full. Clear one before adding another.',
      );
    }

    final targetHash = hashFakeName(cleanTarget);
    final duplicate = existing.docs.any(
      (d) => (d.data()['targetHash'] as String?) == targetHash,
    );
    if (duplicate) {
      throw StateError('This student is already on your Crush Radar.');
    }

    final callable = _functions.httpsCallable('registerCrushCommitment');
    final res = await callable.call<Map<String, dynamic>>({
      'targetHash': targetHash,
      'myNameHash': hashFakeName(myFakeName),
      'myFakeName': myFakeName.trim(),
      'targetDisplayHint': maskHint(cleanTarget),
    });
    return (res.data['matched'] as bool?) ?? false;
  }

  /// Removes a secret crush slot silently (the other person never knows).
  Future<void> removeCrush(String crushId) async {
    if (_uid.isEmpty) return;
    await _db
        .collection('users')
        .doc(_uid)
        .collection('crushes')
        .doc(crushId)
        .delete();
  }

  /// Marks a mutual match as revealed by the current user.
  Future<void> markMatchRevealed(String matchId) async {
    if (_uid.isEmpty) return;
    await _db.collection('crush_matches').doc(matchId).update({
      'revealedByUids': FieldValue.arrayUnion([_uid]),
    });
  }

  // --------------------------------------------------------------------------
  // 2. ANONYMOUS SPOT CHECK-INS (LIVE CAMPUS HEATMAP)
  // --------------------------------------------------------------------------

  /// Streams live aggregated crowd counts for all 8 GMCS spots.
  Stream<List<SpotPulseSummary>> watchCampusHeatmap() {
    final nowTs = Timestamp.fromDate(DateTime.now());
    return _db
        .collection('spot_checkins')
        .where('expiresAt', isGreaterThan: nowTs)
        .snapshots()
        .map((snap) {
      final checkins = snap.docs
          .map(CampusSpotCheckin.fromDoc)
          .where((c) => !c.isExpired)
          .toList();

      return campusSpots.map((spot) {
        final atSpot = checkins.where((c) => c.spotId == spot.id).toList();
        final vibeFreq = <String, int>{};
        CampusSpotCheckin? mine;
        for (final c in atSpot) {
          if (c.vibe.isNotEmpty) {
            vibeFreq[c.vibe] = (vibeFreq[c.vibe] ?? 0) + 1;
          }
          if (c.uid == _uid) mine = c;
        }
        final sortedVibes = vibeFreq.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        return SpotPulseSummary(
          spot: spot,
          activeCount: atSpot.length,
          topVibes: sortedVibes.take(2).map((e) => e.key).toList(),
          myCheckedIn: mine != null,
          myExpiresAt: mine?.expiresAt,
        );
      }).toList()
        ..sort((a, b) => b.activeCount.compareTo(a.activeCount));
    });
  }

  /// Checks in anonymously at a campus spot for 2 hours (overwrites prior spot).
  Future<void> checkInAtSpot({
    required String spotId,
    required String vibe,
  }) async {
    if (_uid.isEmpty) return;
    final now = DateTime.now();
    final record = CampusSpotCheckin(
      uid: _uid,
      spotId: spotId,
      vibe: vibe.trim(),
      checkedInAt: now,
      expiresAt: now.add(checkinTtl),
    );
    await _db.collection('spot_checkins').doc(_uid).set(record.toMap());
  }

  /// Clears the user's current spot check-in immediately.
  Future<void> clearSpotCheckin() async {
    if (_uid.isEmpty) return;
    await _db.collection('spot_checkins').doc(_uid).delete();
  }

  // --------------------------------------------------------------------------
  // 3. POP-UP 24H ROOMS
  // --------------------------------------------------------------------------

  /// Streams active non-expired Pop-Up Rooms ordered by activity.
  Stream<List<PopupRoom>> watchActivePopupRooms({String? topicFilter}) {
    final Query<Map<String, dynamic>> q = _db
        .collection('popup_rooms')
        .where('archived', isEqualTo: false)
        .where('expiresAt', isGreaterThan: Timestamp.fromDate(DateTime.now()))
        .orderBy('expiresAt', descending: false)
        .limit(40);

    return q.snapshots().map((snap) {
      var list = snap.docs
          .map(PopupRoom.fromDoc)
          .where((r) => !r.isExpired)
          .toList();
      if (topicFilter != null && topicFilter.isNotEmpty && topicFilter != 'All') {
        list = list.where((r) => r.topicTag == topicFilter).toList();
      }
      list.sort((a, b) {
        if (a.isPinnedByOwner != b.isPinnedByOwner) {
          return a.isPinnedByOwner ? -1 : 1;
        }
        return b.messageCount.compareTo(a.messageCount);
      });
      return list;
    });
  }

  /// Creates a new 24-hour auto-destructing Pop-Up Room.
  Future<String> createPopupRoom({
    required String title,
    required String topicTag,
    required String description,
    required String creatorName,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.length < 4 || cleanTitle.length > 60) {
      throw ArgumentError('Room title must be 4 to 60 characters.');
    }
    final now = DateTime.now();
    final ref = await _db.collection('popup_rooms').add({
      'title': cleanTitle,
      'topicTag': topicTag,
      'description': description.trim(),
      'creatorUid': _uid,
      'creatorName': creatorName,
      'createdAt': Timestamp.fromDate(now),
      'expiresAt': Timestamp.fromDate(now.add(popupRoomTtl)),
      'memberCount': 1,
      'messageCount': 0,
      'isPinnedByOwner': false,
      'archived': false,
    });
    return ref.id;
  }

  /// Streams messages in a specific Pop-Up Room.
  Stream<List<PopupRoomMessage>> watchPopupMessages(String roomId) {
    return _db
        .collection('popup_rooms')
        .doc(roomId)
        .collection('messages')
        .orderBy('createdAt', descending: true)
        .limit(150)
        .snapshots()
        .map((s) => s.docs.map(PopupRoomMessage.fromDoc).toList());
  }

  /// Sends a message or sticker inside an active Pop-Up Room.
  Future<void> sendPopupMessage({
    required String roomId,
    required String senderName,
    required String text,
    String? replyToId,
    String? replyToPreview,
    String? stickerId,
    String? karmaBadge,
  }) async {
    final clean = text.trim();
    if (clean.isEmpty && stickerId == null) return;
    final roomRef = _db.collection('popup_rooms').doc(roomId);
    final batch = _db.batch();
    final msgRef = roomRef.collection('messages').doc();
    batch.set(msgRef, {
      'uid': _uid,
      'senderName': senderName,
      'text': clean,
      'createdAt': FieldValue.serverTimestamp(),
      if (replyToId != null) 'replyToId': replyToId,
      if (replyToPreview != null) 'replyToPreview': replyToPreview,
      if (stickerId != null) 'stickerId': stickerId,
      if (karmaBadge != null) 'karmaBadge': karmaBadge,
    });
    batch.update(roomRef, {
      'messageCount': FieldValue.increment(1),
    });
    await batch.commit();
  }
}
