import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/v6_models.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v6.0 — Track 2: Midnight Campus Quiz Duel & Time Capsule Service
/// ----------------------------------------------------------------------------
class RitualsAndQuizService {
  RitualsAndQuizService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  String get _uid => _auth.currentUser?.uid ?? '';

  /// Curated rapid-fire MBBS + GMCS campus lore question bank.
  static const List<QuizQuestion> questionBank = [
    QuizQuestion(
      id: 'q1',
      category: 'Anatomy',
      prompt: 'Which nerve injury causes classic "winging of the scapula"?',
      options: [
        'Axillary nerve',
        'Long thoracic nerve',
        'Musculocutaneous nerve',
        'Suprascapular nerve',
      ],
      correctIndex: 1,
      explanation: 'Long thoracic nerve (C5–C7) innervates serratus anterior.',
    ),
    QuizQuestion(
      id: 'q2',
      category: 'Physiology',
      prompt: 'Which phase of the cardiac action potential is caused by L-type Ca2+ influx?',
      options: ['Phase 0', 'Phase 1', 'Phase 2 (Plateau)', 'Phase 4'],
      correctIndex: 2,
      explanation: 'Slow inward Ca2+ current balances K+ efflux during Phase 2.',
    ),
    QuizQuestion(
      id: 'q3',
      category: 'Pharmacology',
      prompt: 'What is the specific antidote for acute acetaminophen (paracetamol) overdose?',
      options: ['Naloxone', 'Flumazenil', 'N-acetylcysteine', 'Atropine'],
      correctIndex: 2,
      explanation: 'N-acetylcysteine replenishes hepatic glutathione to neutralize NAPQI.',
    ),
    QuizQuestion(
      id: 'q4',
      category: 'Pathology',
      prompt: 'Aschoff bodies in the myocardium are pathognomonic of which condition?',
      options: [
        'Infective endocarditis',
        'Rheumatic heart disease',
        'Viral myocarditis',
        'Dilated cardiomyopathy',
      ],
      correctIndex: 1,
      explanation: 'Aschoff bodies with Anitschkow caterpillar cells define rheumatic fever.',
    ),
    QuizQuestion(
      id: 'q5',
      category: 'Campus Lore',
      prompt: 'What is the minimum NMC attendance threshold required to sit for Prof exams?',
      options: ['65%', '70%', '75% theory & 80% practical', '85% flat'],
      correctIndex: 2,
      explanation: 'NMC guidelines require 75% in theory and 80% in practical/clinical.',
    ),
  ];

  /// IST week key. Must match submitQuizDuelScore (Asia/Kolkata), not the phone timezone.
  static String currentWeekKey({DateTime? now}) {
    final utc = (now ?? DateTime.now()).toUtc();
    final ist = utc.add(const Duration(hours: 5, minutes: 30));
    final year = ist.year;
    final start = DateTime.utc(year, 1, 1);
    final dayOfYear = ist.difference(start).inDays + 1;
    final week = ((dayOfYear - ist.weekday + 10) / 7).floor().clamp(1, 53);
    return '$year-W${week.toString().padLeft(2, '0')}';
  }

  /// Calculates final quiz duel score combining accuracy + speed bonus.
  static int computeDuelScore({
    required int correctCount,
    required int elapsedMs,
    int maxDurationMs = 120000,
  }) {
    final accuracyPts = correctCount * 100;
    final remaining = (maxDurationMs - elapsedMs).clamp(0, maxDurationMs);
    final speedBonus = correctCount == 0 ? 0 : (remaining / 1000).round();
    return accuracyPts + speedBonus;
  }

  Stream<List<QuizLeaderboardEntry>> watchWeeklyLeaderboard() {
    final wk = currentWeekKey();
    return _db
        .collection('quiz_leaderboard')
        .where('weekKey', isEqualTo: wk)
        .orderBy('bestScore', descending: true)
        .limit(25)
        .snapshots()
        .map((s) => s.docs.map(QuizLeaderboardEntry.fromDoc).toList());
  }

  Future<void> submitQuizScore({
    required String fakeName,
    required int score,
    required int elapsedMs,
    int? correctCount,
  }) async {
    if (_uid.isEmpty) return;
    final wk = currentWeekKey();
    final fn = FirebaseFunctions.instanceFor(region: 'asia-south1')
        .httpsCallable('submitQuizDuelScore');
    await fn.call<Map<String, dynamic>>({
      'fakeName': fakeName,
      'correctCount': correctCount ?? (score ~/ 100).clamp(0, 5),
      'elapsedMs': elapsedMs.clamp(2000, 180000),
      'weekKey': wk,
    });
  }

  // --------------------------------------------------------------------------
  // CAMPUS TIME CAPSULE
  // --------------------------------------------------------------------------

  Stream<List<TimeCapsuleEntry>> watchTimeCapsules() {
    final safeNow = DateTime.now().toUtc().subtract(const Duration(minutes: 2));
    final nowTs = Timestamp.fromDate(safeNow);
    return _db
        .collection('time_capsules')
        .where('unlockAt', isLessThanOrEqualTo: nowTs)
        .orderBy('unlockAt', descending: true)
        .limit(50)
        .snapshots()
        .map((s) => s.docs.map(TimeCapsuleEntry.fromDoc).toList());
  }

  Stream<List<TimeCapsuleEntry>> watchMySealedCapsules() {
    if (_uid.isEmpty) return Stream.value(const []);
    return _db
        .collection('time_capsules')
        .where('authorUid', isEqualTo: _uid)
        .orderBy('unlockAt', descending: false)
        .limit(30)
        .snapshots()
        .map((s) => s.docs.map(TimeCapsuleEntry.fromDoc).toList());
  }

  Future<void> sealTimeCapsule({
    required String milestoneTitle,
    required String message,
    required DateTime unlockAt,
  }) async {
    if (message.trim().length < 8) {
      throw ArgumentError('Write at least 8 characters for your future campus self.');
    }
    if (!unlockAt.isAfter(DateTime.now())) {
      throw ArgumentError('Unlock date must be in the future.');
    }
    await _db.collection('time_capsules').add({
      'milestoneTitle': milestoneTitle.trim(),
      'message': message.trim(),
      'authorUid': _uid,
      'unlockAt': Timestamp.fromDate(unlockAt),
      'createdAt': FieldValue.serverTimestamp(),
      'reactionsCount': 0,
      'notified': false,
    });
  }
}
