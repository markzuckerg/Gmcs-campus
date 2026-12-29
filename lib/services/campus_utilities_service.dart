import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/v6_models.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v6.0 — Track 1: Daily Campus Survival Utilities Service
/// 1. Anonymous Notes & PYQ Vault (subject-tagged, upvote-ranked, offline bookmarking)
/// 2. Private On-Device 75% Attendance & Bunk Calculator (SharedPreferences)
/// 3. Anonymous-until-DM Campus Marketplace & Lost-and-Found Board
/// ----------------------------------------------------------------------------
class CampusUtilitiesService {
  CampusUtilitiesService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  static const String _kAttendanceKey = 'gmcs_v6_attendance_subjects';
  static const String _kBookmarksKey = 'gmcs_v6_bookmarked_notes';

  static const List<String> mbbsSubjects = [
    'Anatomy',
    'Physiology',
    'Biochemistry',
    'Pathology',
    'Pharmacology',
    'Microbiology',
    'Forensic Med',
    'Community Med',
    'Medicine',
    'Surgery',
  ];

  static const List<String> profYears = [
    '1st Prof',
    '2nd Prof',
    '3rd Prof Part 1',
    '3rd Prof Part 2',
    'Intern',
  ];

  static const List<String> listingCategories = [
    'Textbooks',
    'Stethoscope & Kit',
    'Aprons & Scrubs',
    'Hostel Gear',
    'ID Card / Keys',
    'Electronics',
  ];

  String get _uid => _auth.currentUser?.uid ?? '';

  // --------------------------------------------------------------------------
  // 1. ANONYMOUS NOTES & PYQ VAULT
  // --------------------------------------------------------------------------

  Stream<List<CampusNoteDrop>> watchNotes({
    String subjectFilter = 'All',
    bool pyqOnly = false,
  }) {
    return _db
        .collection('notes_vault')
        .orderBy('upvotes', descending: true)
        .limit(80)
        .snapshots()
        .map((snap) {
      var list = snap.docs.map(CampusNoteDrop.fromDoc).toList();
      if (subjectFilter != 'All') {
        list = list.where((n) => n.subject == subjectFilter).toList();
      }
      if (pyqOnly) {
        list = list.where((n) => n.isPyq).toList();
      }
      return list;
    });
  }

  Future<void> publishNoteDrop({
    required String subject,
    required String profYear,
    required String title,
    required String contentSummary,
    required String uploaderName,
    required bool isPyq,
    String? attachmentUrl,
  }) async {
    final cleanTitle = title.trim();
    final cleanBody = contentSummary.trim();
    if (cleanTitle.length < 6 || cleanBody.length < 25) {
      throw ArgumentError('Add a title (6+ chars) and summary (25+ chars).');
    }
    final batch = _db.batch();
    batch.set(_db.collection('notes_vault').doc(), {
      'subject': subject,
      'profYear': profYear,
      'title': cleanTitle,
      'contentSummary': cleanBody,
      'uploaderUid': _uid,
      'uploaderName': uploaderName,
      'upvotes': 0,
      'upvoterUids': const <String>[],
      'isPyq': isPyq,
      if (attachmentUrl != null) 'attachmentUrl': attachmentUrl,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(_db.collection('users').doc(_uid), {
      'lastNoteAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  Future<void> toggleNoteUpvote(CampusNoteDrop note) async {
    if (_uid.isEmpty) return;
    final voteRef = _db
        .collection('notes_vault')
        .doc(note.id)
        .collection('upvotes')
        .doc(_uid);
    final snap = await voteRef.get();
    if (snap.exists) {
      await voteRef.delete();
    } else {
      await voteRef.set({'uid': _uid, 'noteId': note.id, 'createdAt': FieldValue.serverTimestamp()});
    }
  }

  Stream<Set<String>> watchMyUpvotedNoteIds() {
    if (_uid.isEmpty) return Stream.value(const <String>{});
    return _db
        .collectionGroup('upvotes')
        .where('uid', isEqualTo: _uid)
        .snapshots()
        .map((s) => s.docs
            .map((d) => (d.data()['noteId'] as String?) ?? d.reference.parent.parent?.id ?? '')
            .where((id) => id.isNotEmpty)
            .toSet(),);
  }

  Future<Set<String>> loadBookmarkedNoteIds() async {
    final sp = await SharedPreferences.getInstance();
    return (sp.getStringList(_kBookmarksKey) ?? const []).toSet();
  }

  Future<Set<String>> toggleNoteBookmark(String noteId) async {
    final sp = await SharedPreferences.getInstance();
    final current = (sp.getStringList(_kBookmarksKey) ?? const []).toSet();
    if (current.contains(noteId)) {
      current.remove(noteId);
    } else {
      current.add(noteId);
    }
    await sp.setStringList(_kBookmarksKey, current.toList());
    return current;
  }

  // --------------------------------------------------------------------------
  // 2. PRIVATE 75% ATTENDANCE & BUNK CALCULATOR (100% ON-DEVICE)
  // --------------------------------------------------------------------------

  Future<List<SubjectAttendance>> loadAttendanceSubjects() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_kAttendanceKey);
    if (raw == null || raw.isEmpty) {
      return const [
        SubjectAttendance(
          id: 'anatomy',
          subjectName: 'Anatomy',
          attended: 32,
          totalHeld: 40,
        ),
        SubjectAttendance(
          id: 'physiology',
          subjectName: 'Physiology',
          attended: 26,
          totalHeld: 36,
        ),
        SubjectAttendance(
          id: 'biochemistry',
          subjectName: 'Biochemistry',
          attended: 22,
          totalHeld: 28,
        ),
      ];
    }
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((e) => SubjectAttendance.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> saveAttendanceSubjects(List<SubjectAttendance> subjects) async {
    final sp = await SharedPreferences.getInstance();
    final encoded = jsonEncode(subjects.map((e) => e.toJson()).toList());
    await sp.setString(_kAttendanceKey, encoded);
  }

  // --------------------------------------------------------------------------
  // 3. CAMPUS BUY/SELL & LOST-AND-FOUND BOARD
  // --------------------------------------------------------------------------

  Stream<List<CampusListing>> watchListings({required ListingKind kind}) {
    return _db
        .collection('campus_listings')
        .where('kind', isEqualTo: kind.name)
        .where('resolved', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .limit(60)
        .snapshots()
        .map((s) => s.docs.map(CampusListing.fromDoc).toList());
  }

  Future<void> createListing({
    required ListingKind kind,
    required String title,
    required String description,
    required String category,
    required int priceInr,
    required String sellerName,
    String? locationHint,
  }) async {
    if (title.trim().length < 3) {
      throw ArgumentError('Enter a clear item title.');
    }
    final batch = _db.batch();
    batch.set(_db.collection('campus_listings').doc(), {
      'kind': kind.name,
      'title': title.trim(),
      'description': description.trim(),
      'category': category,
      'priceInr': priceInr.clamp(0, 200000),
      'sellerUid': _uid,
      'sellerName': sellerName,
      'resolved': false,
      if (locationHint != null && locationHint.trim().isNotEmpty)
        'locationHint': locationHint.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(_db.collection('users').doc(_uid), {
      'lastListingAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  Future<void> markListingResolved(String listingId) async {
    await _db.collection('campus_listings').doc(listingId).update({
      'resolved': true,
    });
  }
}
