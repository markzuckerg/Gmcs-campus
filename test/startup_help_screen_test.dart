import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gmcs_campus/core/theme.dart';
import 'package:gmcs_campus/screens/startup_help_screen.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _loadFont(String family, String asset) async {
  final loader = FontLoader(family)..addFont(rootBundle.load(asset));
  await loader.load();
}

void main() {
  setUp(resetStartupHelpDismissal);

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
    await _loadFont('Fraunces_700', 'assets/fonts/Fraunces-Bold.ttf');
  });

  Future<void> pumpHelp(
    WidgetTester tester, {
    required Widget home,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: campusTheme(),
        home: home,
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
  }

  Future<void> disposeHelp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }

  testWidgets('startup help screen shows admin contact and copies the email',
      (tester) async {
    var nextPressed = false;
    await pumpHelp(
      tester,
      home: StartupHelpScreen(onNext: () => nextPressed = true),
    );

    expect(find.text('NEED A HAND?'), findsOneWidget);
    expect(find.text('Contact the admin'), findsOneWidget);
    expect(find.textContaining('password resets'), findsOneWidget);
    expect(find.textContaining('name changes'), findsOneWidget);
    expect(find.textContaining('feedback'), findsOneWidget);
    expect(find.text(kCampusAdminEmail), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('Copied'), findsNothing);

    await tester.tap(find.text(kCampusAdminEmail));
    await tester.pump();

    expect(find.text('Copied'), findsOneWidget);
    expect(nextPressed, isFalse);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Copied'), findsNothing);

    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(nextPressed, isTrue);
    await disposeHelp(tester);
  });

  testWidgets('Next dismisses the startup help screen for the current session',
      (tester) async {
    await pumpHelp(
      tester,
      home: const StartupHelpGate(
        child: Scaffold(body: Text('Campus home')),
      ),
    );

    expect(find.text('Contact the admin'), findsOneWidget);
    expect(find.text('Campus home'), findsNothing);

    await tester.tap(find.text('Next'));
    await tester.pump();

    expect(find.text('Contact the admin'), findsNothing);
    expect(find.text('Campus home'), findsOneWidget);
    await disposeHelp(tester);
  });
}
