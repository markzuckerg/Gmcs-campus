import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gmcs_campus/core/exceptions.dart';
import 'package:gmcs_campus/core/utils.dart';
import 'package:gmcs_campus/models/models.dart';
import 'package:gmcs_campus/services/optimistic_queue.dart';
import 'package:gmcs_campus/widgets/media_widgets.dart';
import 'package:gmcs_campus/widgets/poll_widgets.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _loadFont(String family, String asset) async {
  final loader = FontLoader(family)..addFont(rootBundle.load(asset));
  await loader.load();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await _loadFont('Outfit', 'assets/fonts/Outfit-Regular.ttf');
    await _loadFont('Outfit_regular', 'assets/fonts/Outfit-Regular.ttf');
    await _loadFont('Outfit_500', 'assets/fonts/Outfit-Medium.ttf');
    await _loadFont('Outfit_600', 'assets/fonts/Outfit-SemiBold.ttf');
    await _loadFont('Outfit_700', 'assets/fonts/Outfit-Bold.ttf');
    await _loadFont('Fraunces', 'assets/fonts/Fraunces-SemiBold.ttf');
    await _loadFont('Fraunces_600', 'assets/fonts/Fraunces-SemiBold.ttf');
  });

  group('OptimisticOutbox', () {
    const me = Profile(
      uid: 'u1',
      fakeName: 'Night Owl',
      alertsOn: true,
      banned: false,
    );

    test('removes stub after successful send', () async {
      final outbox = OptimisticOutbox();
      final err = await outbox.enqueue(
        me: me,
        text: 'Hello campus',
        sendAction: () async {},
      );
      expect(err, isNull);
      expect(outbox.pendingLines, isEmpty);
    });

    test('marks message failed on error and succeeds on retry', () async {
      final outbox = OptimisticOutbox();
      var attempt = 0;
      final err = await outbox.enqueue(
        me: me,
        text: 'Offline msg',
        sendAction: () async {
          attempt += 1;
          if (attempt == 1) throw const CampusException('Offline');
        },
      );
      expect(err, isNotNull);
      expect(outbox.pendingLines.length, 1);
      expect(outbox.pendingLines.first.deliveryState, DeliveryState.failed);

      final retryErr = await outbox.retry(outbox.pendingLines.first.id);
      expect(retryErr, isNull);
      expect(outbox.pendingLines, isEmpty);
    });
  });

  group('Edit window & formatting helpers', () {
    test('canEditOrUnsend enforces 120-second window and sender ownership', () {
      final now = DateTime(2026, 11, 22, 16, 0, 0);
      final recent = ChatLine(
        id: 'm1',
        senderId: 'u1',
        senderName: 'Night Owl',
        text: 'Typo',
        createdAt: now.subtract(const Duration(seconds: 45)),
      );
      final old = ChatLine(
        id: 'm2',
        senderId: 'u1',
        senderName: 'Night Owl',
        text: 'Old',
        createdAt: now.subtract(const Duration(seconds: 180)),
      );
      expect(recent.canEditOrUnsend('u1', now: now), isTrue);
      expect(recent.canEditOrUnsend('u2', now: now), isFalse);
      expect(old.canEditOrUnsend('u1', now: now), isFalse);
    });

    test('formatDurationMs formats audio lengths cleanly', () {
      expect(formatDurationMs(0), '0:00');
      expect(formatDurationMs(7400), '0:07');
      expect(formatDurationMs(65000), '1:05');
    });

    test('validEmail accepts campus addresses and rejects junk', () {
      expect(validEmail('night.owl@gmcs.campus'), isTrue);
      expect(validEmail('  student@example.com  '), isTrue);
      expect(validEmail('not-an-email'), isFalse);
      expect(validEmail('missing-domain@'), isFalse);
    });

    test('prettyTime formats dates older than a day', () async {
      await initializeDateFormatting('en');
      final now = DateTime(2026, 12, 26, 12);
      expect(
        prettyTime(DateTime(2026, 12, 20, 9), now: now),
        '20 Dec',
      );
      expect(clockTime(DateTime(2026, 12, 26, 22, 5)), '10:05 PM');
    });
  });

  group('Widget tests', () {
    testWidgets('DeliveryStatusTick shows Retry on failed state',
        (tester) async {
      var retried = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DeliveryStatusTick(
              state: DeliveryState.failed,
              mine: true,
              onRetry: () => retried = true,
            ),
          ),
        ),
      );
      expect(find.text('Retry'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
      expect(retried, isTrue);
    });

    testWidgets('CampusPollCard displays options and handles vote tap',
        (tester) async {
      int? votedIdx;
      final poll = CampusPoll(
        id: 'poll1',
        question: 'Best canteen item?',
        options: const ['Chai', 'Samosa'],
        counts: const [10, 5],
        totalVotes: 15,
        createdByName: 'Night Owl',
        scope: 'chitchats',
        createdAt: DateTime.now(),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CampusPollCard(
              poll: poll,
              myVoteIndex: null,
              onVote: (idx) => votedIdx = idx,
            ),
          ),
        ),
      );
      expect(find.text('Best canteen item?'), findsOneWidget);
      await tester.tap(find.text('Samosa'));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
      expect(votedIdx, 1);
    });
  });
}
