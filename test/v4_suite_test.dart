import 'package:flutter_test/flutter_test.dart';
import 'package:gmcs_campus/core/theme_engine.dart';
import 'package:gmcs_campus/models/models.dart';
import 'package:gmcs_campus/screens/after_hours_screen.dart';
import 'package:gmcs_campus/services/e2ee_x25519_service.dart';
import 'package:gmcs_campus/services/rituals_and_quiz_service.dart';

void main() {
  group('X25519 authenticated encryption', () {
    test('encrypts and decrypts round-trip with a fresh nonce each time', () async {
      final e2ee = E2eeX25519Service();
      final alice = await e2ee.generateEphemeralKeyPair();
      final bob = await e2ee.generateEphemeralKeyPair();
      final shared = await e2ee.deriveSharedSecret(
        localKeyPair: alice,
        remotePublicKey: await bob.extractPublicKey(),
      );
      final enc1 = await e2ee.encryptMessage(
        plaintext: 'Meet at the canteen at 5?',
        sharedKey: shared,
      );
      final enc2 = await e2ee.encryptMessage(
        plaintext: 'Meet at the canteen at 5?',
        sharedKey: shared,
      );
      expect(enc1, isNot(enc2));
      final dec = await e2ee.decryptMessage(envelope: enc1, sharedKey: shared);
      expect(dec, 'Meet at the canteen at 5?');
    });

    test('rejects tampered ciphertext', () async {
      final e2ee = E2eeX25519Service();
      final alice = await e2ee.generateEphemeralKeyPair();
      final bob = await e2ee.generateEphemeralKeyPair();
      final shared = await e2ee.deriveSharedSecret(
        localKeyPair: alice,
        remotePublicKey: await bob.extractPublicKey(),
      );
      final enc = await e2ee.encryptMessage(
        plaintext: 'Secret campus tea',
        sharedKey: shared,
      );
      final parts = enc.split(':');
      parts[2] = parts[2].replaceRange(0, 1, parts[2].startsWith('A') ? 'B' : 'A');
      final tampered = parts.join(':');
      expect(
        () => e2ee.decryptMessage(envelope: tampered, sharedKey: shared),
        throwsA(anything),
      );
    });
  });

  group('AfterHoursScreen schedule window', () {
    test('opens between 10 PM and 4 AM IST and locks during daytime', () {
      // Device-local constructors would drift; these instants are UTC.
      expect(
        AfterHoursScreen.isOpenNow(DateTime.utc(2026, 11, 22, 16, 30)),
        isTrue,
      ); // 22:00 IST
      expect(
        AfterHoursScreen.isOpenNow(DateTime.utc(2026, 11, 22, 21, 0)),
        isTrue,
      ); // 02:30 IST
      expect(
        AfterHoursScreen.isOpenNow(DateTime.utc(2026, 11, 22, 22, 30)),
        isFalse,
      ); // 04:00 IST
      expect(
        AfterHoursScreen.isOpenNow(DateTime.utc(2026, 11, 22, 9, 30)),
        isFalse,
      ); // 15:00 IST
    });

    test('reports Open now after midnight IST instead of counting to 10 PM', () {
      expect(
        AfterHoursScreen.timeUntilOpen(DateTime.utc(2026, 11, 22, 21, 0)),
        'Open now',
      );
    });
  });

  group('Quiz week key', () {
    test('uses the IST calendar date rather than the phone timezone', () {
      // 2026-11-22 20:00 UTC is already 2026-11-23 in IST.
      final key = RitualsAndQuizService.currentWeekKey(
        now: DateTime.utc(2026, 11, 22, 20),
      );
      expect(key, '2026-W48');
      expect(
        RitualsAndQuizService.currentWeekKey(now: DateTime.utc(2026, 11, 22, 20)),
        RitualsAndQuizService.currentWeekKey(now: DateTime.utc(2026, 11, 22, 20, 0, 1)),
      );
    });
  });

  group('ThemeEngine & Streak flair', () {
    test('exposes all 5 curated palettes', () {
      expect(CampusPalettes.all.length, 5);
      expect(
        CampusPalettes.byId(CampusThemeId.amoledBlack).bg.toARGB32(),
        0xFF000000,
      );
    });

    test('formats sender streak flair for 3+ day streaks', () {
      final line = ChatLine(
        id: '1',
        senderId: 'u1',
        senderName: 'Night Owl',
        senderStreak: 7,
        text: 'Yo',
        createdAt: DateTime.now(),
      );
      expect(line.displayNameWithFlair, 'Night Owl · 7d🔥');
    });
  });
}
