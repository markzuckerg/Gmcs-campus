import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gmcs_campus/models/models.dart';
import 'package:gmcs_campus/models/v6_models.dart';
import 'package:gmcs_campus/services/e2ee_x25519_service.dart';
import 'package:gmcs_campus/services/optimistic_queue.dart';
import 'package:gmcs_campus/services/rituals_and_quiz_service.dart';

void main() {
  group('GMCS CAMPUS v6.0 — Survival Utilities & Rituals', () {
    test('75% Attendance Calculator computes safe bunks and recovery accurately', () {
      const safeSub = SubjectAttendance(
        id: 'anat',
        subjectName: 'Anatomy',
        attended: 36,
        totalHeld: 40,
      );
      expect(safeSub.isSafe, isTrue);
      expect(safeSub.safeBunksAvailable, equals(8));
      expect(safeSub.classesNeededToRecover, equals(0));

      const lowSub = SubjectAttendance(
        id: 'phys',
        subjectName: 'Physiology',
        attended: 20,
        totalHeld: 30,
      );
      expect(lowSub.isSafe, isFalse);
      expect(lowSub.safeBunksAvailable, equals(0));
      // (20 + x) / (30 + x) >= 0.75 => 20 + x >= 22.5 + 0.75x => 0.25x >= 2.5 => x >= 10
      expect(lowSub.classesNeededToRecover, equals(10));
    });

    test('Midnight Quiz Duel score rewards accuracy and speed bonus', () {
      final fast = RitualsAndQuizService.computeDuelScore(
        correctCount: 5,
        elapsedMs: 20000,
      );
      final slow = RitualsAndQuizService.computeDuelScore(
        correctCount: 5,
        elapsedMs: 110000,
      );
      final zero = RitualsAndQuizService.computeDuelScore(
        correctCount: 0,
        elapsedMs: 10000,
      );
      expect(fast, greaterThan(slow));
      expect(zero, equals(0));
    });

    test('Campus Time Capsule enforces lock countdown until unlockAt', () {
      final now = DateTime(2026, 11, 23, 12, 0);
      final locked = TimeCapsuleEntry(
        id: 'tc1',
        milestoneTitle: 'After Prof Exams',
        message: 'We survived 1st Prof!',
        authorUid: 'u1',
        unlockAt: now.add(const Duration(days: 10, hours: 4)),
        createdAt: now,
        reactionsCount: 0,
      );
      expect(locked.isUnlocked(now: now), isFalse);
      expect(locked.countdownLabel(now: now), contains('10d'));
      expect(
        locked.isUnlocked(now: now.add(const Duration(days: 11))),
        isTrue,
      );
    });
  });

  group('GMCS CAMPUS v6.0 — X25519 + AES-256-GCM E2EE Handshake', () {
    test('Two peers derive identical shared secret, encrypt/decrypt & match Safety Number', () async {
      final e2ee = E2eeX25519Service();
      final aliceKp = await e2ee.generateEphemeralKeyPair();
      final bobKp = await e2ee.generateEphemeralKeyPair();
      final alicePub = await aliceKp.extractPublicKey();
      final bobPub = await bobKp.extractPublicKey();

      final aliceSecret = await e2ee.deriveSharedSecret(
        localKeyPair: aliceKp,
        remotePublicKey: bobPub,
      );
      final bobSecret = await e2ee.deriveSharedSecret(
        localKeyPair: bobKp,
        remotePublicKey: alicePub,
      );

      final envelope = await e2ee.encryptMessage(
        plaintext: 'Meet at central canteen at 11 PM',
        sharedKey: aliceSecret,
      );
      expect(envelope.startsWith('v6:'), isTrue);

      final decrypted = await e2ee.decryptMessage(
        envelope: envelope,
        sharedKey: bobSecret,
      );
      expect(decrypted, equals('Meet at central canteen at 11 PM'));

      final snA = E2eeX25519Service.computeSafetyNumber(
        publicKeyA: Uint8List.fromList(alicePub.bytes),
        publicKeyB: Uint8List.fromList(bobPub.bytes),
      );
      final snB = E2eeX25519Service.computeSafetyNumber(
        publicKeyA: Uint8List.fromList(bobPub.bytes),
        publicKeyB: Uint8List.fromList(alicePub.bytes),
      );
      expect(snA, equals(snB));
      expect(snA.length, equals(14)); // 12 digits + 2 spaces
    });
  });

  group('GMCS CAMPUS v6.5 — Outbox & Hardening', () {
    test('OptimisticOutbox reconciles pre-generated server doc IDs without duplicate flicker', () async {
      final outbox = OptimisticOutbox();
      const me = Profile(
        uid: 'u1',
        fakeName: 'Night Owl',
        banned: false,
        shadowBanned: false,
        alertsOn: true,
        streakDays: 7,
      );
      await outbox.enqueue(
        me: me,
        text: 'Testing outbox dedup',
        docId: 'srv_msg_101',
        sendAction: () async {},
      );
      expect(outbox.pendingLines.length, equals(1));
      expect(outbox.pendingLines.first.id, equals('srv_msg_101'));
      expect(outbox.pendingLines.first.senderStreak, equals(7));

      outbox.reconcileWithServerIds({'other_id'});
      expect(outbox.pendingLines.length, equals(1));

      outbox.reconcileWithServerIds({'srv_msg_101'});
      expect(outbox.pendingLines, isEmpty);
    });
  });
}
