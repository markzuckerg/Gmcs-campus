import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:gmcs_campus/models/v5_models.dart';
import 'package:gmcs_campus/services/chat_power_service.dart';
import 'package:gmcs_campus/services/karma_cosmetics_service.dart';
import 'package:gmcs_campus/services/media_compression_service.dart';
import 'package:gmcs_campus/services/privacy_lock_service.dart';
import 'package:gmcs_campus/services/remote_config_telemetry_service.dart';
import 'package:gmcs_campus/services/smart_push_service.dart';
import 'package:gmcs_campus/services/viral_loops_service.dart';

void main() {
  group('GMCS CAMPUS v5.0 — Viral Social Loops', () {
    test('Crush Radar SHA-256 hash normalizes whitespace and casing', () {
      final h1 = ViralLoopsService.hashFakeName('  Night   Owl  ');
      final h2 = ViralLoopsService.hashFakeName('night owl');
      final h3 = ViralLoopsService.hashFakeName('Stargazer');
      expect(h1, equals(h2));
      expect(h1.length, equals(64));
      expect(h1, isNot(equals(h3)));
    });

    test('Crush Radar maskHint hides middle characters safely', () {
      expect(ViralLoopsService.maskHint('Night Owl'), equals('Ni***wl'));
      expect(ViralLoopsService.maskHint('Ace'), equals('A**'));
    });

    test('CampusSpotCheckin expiration and remaining time math', () {
      final now = DateTime.now();
      final active = CampusSpotCheckin(
        uid: 'u1',
        spotId: 'canteen',
        vibe: 'Chai break',
        checkedInAt: now,
        expiresAt: now.add(const Duration(hours: 2)),
      );
      final expired = CampusSpotCheckin(
        uid: 'u2',
        spotId: 'library',
        vibe: 'Studying',
        checkedInAt: now.subtract(const Duration(hours: 3)),
        expiresAt: now.subtract(const Duration(hours: 1)),
      );
      expect(active.isExpired, isFalse);
      expect(active.remaining.inMinutes, greaterThan(110));
      expect(expired.isExpired, isTrue);
      expect(expired.remaining, equals(Duration.zero));
    });

    test('PopupRoom remainingLabel formats hours and minutes cleanly', () {
      final now = DateTime.now();
      final room = PopupRoom(
        id: 'r1',
        title: 'Anatomy Viva Panic',
        topicTag: 'Exam Panic',
        description: 'Slide 14 notes',
        creatorUid: 'u1',
        creatorName: 'Night Owl',
        createdAt: now,
        expiresAt: now.add(const Duration(hours: 5, minutes: 22)),
        memberCount: 12,
        messageCount: 44,
        isPinnedByOwner: false,
        archived: false,
      );
      expect(room.isExpired, isFalse);
      expect(room.remainingLabel, contains('h'));
    });
  });

  group('GMCS CAMPUS v5.0 — Chat Power & Voice Room Models', () {
    test('DmBurnPolicy computes accurate burn timestamps', () {
      final base = DateTime(2026, 11, 22, 22, 0);
      expect(DmBurnPolicy.off.computeExpiresAt(base), isNull);
      expect(
        DmBurnPolicy.fiveMinutes.computeExpiresAt(base),
        equals(DateTime(2026, 11, 22, 22, 5)),
      );
      expect(
        DmBurnPolicy.oneHour.computeExpiresAt(base),
        equals(DateTime(2026, 11, 22, 23, 0)),
      );
      expect(
        DmBurnPolicy.twentyFourHours.computeExpiresAt(base),
        equals(DateTime(2026, 11, 23, 22, 0)),
      );
    });

    test('ChatPowerService.isMessageBurned detects expired DM payloads', () {
      final past = DateTime.now().subtract(const Duration(minutes: 2));
      final future = DateTime.now().add(const Duration(minutes: 10));
      expect(ChatPowerService.isMessageBurned({'expiresAt': past}), isTrue);
      expect(ChatPowerService.isMessageBurned({'expiresAt': future}), isFalse);
      expect(ChatPowerService.isMessageBurned(const {}), isFalse);
    });

    test('VoiceRoom enforces max speaker slots cleanly', () {
      final fullRoom = VoiceRoom(
        id: 'vr1',
        title: '2 AM Chai',
        vibeTag: 'Late Night Chai',
        hostUid: 'u1',
        hostName: 'Night Owl',
        createdAt: DateTime.now(),
        speakerCount: 8,
        listenerCount: 19,
        maxSpeakers: 8,
        isLive: true,
        isLocked: false,
      );
      expect(fullRoom.hasSpeakerSlot, isFalse);
      expect(fullRoom.totalParticipants, equals(27));
    });
  });

  group('GMCS CAMPUS v5.0 — Smart Push, Karma, Privacy Lock & Hardening', () {
    test('PushPreferences quiet hours & lock-screen redaction', () {
      const prefs = PushPreferences(
        redactLockScreen: true,
        quietHoursEnabled: true,
        quietStartHour: 2,
        quietEndHour: 8,
      );
      expect(prefs.isInQuietHours(3), isTrue);
      expect(prefs.isInQuietHours(14), isFalse);
      final redacted = prefs.formatPayload(
        rawTitle: 'Stargazer',
        rawBody: 'Meet me at canteen!',
        channel: 'dm',
      );
      expect(redacted.title, equals('GMCS CAMPUS'));
      expect(redacted.body, isNot(contains('canteen')));
    });

    test('Karma tiers and cosmetic unlock progression', () {
      final pts = KarmaCosmeticsService.calculateTotalKarma(
        confessionRelates: 20, // 100
        helpfulReplies: 25, // 200
        amasHosted: 2, // 80
        streakDays: 7, // 70 => 450 total
      );
      expect(pts, equals(450));
      expect(KarmaTier.forPoints(pts), equals(KarmaTier.nightOwl));

      final profile = KarmaProfile(
        uid: 'u1',
        points: pts,
        confessionRelates: 20,
        helpfulReplies: 25,
        amasHosted: 2,
        equippedRingId: null,
        equippedReactionPackId: null,
        equippedThemeId: null,
        unlockedIds: const [],
      );
      final brassHalo = KarmaCosmeticsService.catalog.first;
      final phantomRing = KarmaCosmeticsService.catalog
          .firstWhere((c) => c.id == 'ring_phantom_aurora');
      expect(profile.canAfford(brassHalo), isTrue);
      expect(profile.isUnlocked(brassHalo), isFalse);
      expect(profile.canAfford(phantomRing), isFalse);
    });

    test('PrivacyLockService hashes PINs deterministically', () {
      final h1 = PrivacyLockService.hashPin('2580');
      final h2 = PrivacyLockService.hashPin('2580');
      final h3 = PrivacyLockService.hashPin('9999');
      expect(h1, equals(h2));
      expect(h1, isNot(equals(h3)));
      expect(h1.length, equals(64));
    });

    test('Hostel-Wi-Fi Media Engine encodes & decodes blur-up ThumbHash', () {
      final sample = Uint8List.fromList(List<int>.generate(240, (i) => i % 255));
      final hash = MediaCompressionService.encodeCompactBlurHash(sample);
      expect(hash.isNotEmpty, isTrue);
      final gradient = MediaCompressionService.decodeBlurGradient(hash);
      expect(gradient.colors.length, equals(2));
    });

    test('RemoteConfigTelemetryService supports live kill-switch overrides', () {
      final svc = RemoteConfigTelemetryService.instance;
      svc.applyLocalOverride(
        const RemoteFeatureFlags(
          maintenanceMode: true,
          chaiTableEnabled: false,
        ),
      );
      expect(svc.flags.maintenanceMode, isTrue);
      expect(svc.flags.chaiTableEnabled, isFalse);
      svc.applyLocalOverride(const RemoteFeatureFlags());
      expect(svc.flags.maintenanceMode, isFalse);
    });
  });
}
