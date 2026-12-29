import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'core/browser_history.dart';
import 'core/emulator.dart';
import 'core/theme.dart';
import 'core/theme_engine.dart';
import 'firebase_options.dart';
import 'screens/auth_screens.dart';
import 'screens/chitchat_screen.dart';
import 'screens/confession_screens.dart';
import 'screens/home_screen.dart';
import 'screens/startup_help_screen.dart';
import 'screens/strangers_screens.dart';
import 'screens/v5_hub_integration.dart';
import 'screens/v6_hub_deck.dart';
import 'services/notifications.dart';
import 'services/remote_config_telemetry_service.dart';
import 'services/repo.dart';
import 'services/v5_onboarding_and_deeplink.dart';
import 'state/app_state.dart';
import 'widgets/privacy_shield_widgets.dart';

Route<void>? routeForTarget(String target) {
  switch (target) {
    case 'chitchats':
      return MaterialPageRoute<void>(builder: (_) => const ChitchatScreen());
    case 'confessions':
      return MaterialPageRoute<void>(builder: (_) => const ConfessionsScreen());
    case 'strangers':
      return MaterialPageRoute<void>(builder: (_) => const StrangersScreen());
  }
  return null;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kUseFirebaseEmulator) {
    SemanticsBinding.instance.ensureSemantics();
  }
  await initializeDateFormatting('en');
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await connectFirebaseEmulatorsIfRequested();

  // Firebase App Check protects Firestore, Storage & Cloud Functions against tampered APKs/bots.
  try {
    await FirebaseAppCheck.instance.activate(
      androidProvider: AndroidProvider.playIntegrity,
      appleProvider: AppleProvider.appAttest,
    );
  } catch (_) {}

  await ThemeEngine.instance.init();
  await RemoteConfigTelemetryService.instance.init();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);

  final repo = Repo();
  final controller = AppController(repo);
  await controller.privacyLock.init();
  await controller.smartPush.init();
  controller.routeBuilder = (target) =>
      routeForTarget(target) ??
      routeForTargetV5(
        target: target,
        myUid: controller.me?.uid ?? '',
        myFakeName: controller.me?.fakeName ?? 'Student',
        voiceService: controller.voiceRooms,
      ) ??
      routeForTargetV6(
        target: target,
        myUid: controller.me?.uid ?? '',
        myFakeName: controller.me?.fakeName ?? 'Student',
      );

  try {
    await CampusNotifications.init(
      onOpen: controller.openFromOutside,
      currentSection: () => controller.section,
      onTokenRefresh: repo.saveToken,
    );
  } catch (_) {
    // Web and other non-mobile hosts have no local notification plugin.
  }

  attachCampusBrowserHistory(navigatorKey);
  runApp(CampusApp(controller: controller));
  await controller.start();
  unawaited(_listenForCampusLinks(controller));
}

Future<void> _listenForCampusLinks(AppController controller) async {
  try {
    final links = AppLinks();
    void open(Uri uri) {
      final parsed = ParsedCampusLink.parse(uri.toString());
      final target = switch (parsed.kind) {
        DeepLinkKind.crushRadar => 'crush_radar',
        DeepLinkKind.campusPulse => 'campus_pulse',
        DeepLinkKind.karmaVault => 'karma_vault',
        DeepLinkKind.chaiTable => 'chai_table',
        DeepLinkKind.popupRoom => 'popup_rooms',
        DeepLinkKind.unknown => '',
      };
      if (target.isNotEmpty) controller.openFromOutside(target);
    }

    final initial = await links.getInitialLink();
    if (initial != null) open(initial);
    links.uriLinkStream.listen(open);
  } catch (_) {}
}

class CampusApp extends StatelessWidget {
  const CampusApp({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeEngine.instance,
      builder: (context, _) {
        return MaterialApp(
          title: 'GMCS CAMPUS',
          debugShowCheckedModeBanner: false,
          navigatorKey: navigatorKey,
          navigatorObservers: <NavigatorObserver>[campusBrowserHistoryObserver],
          theme: campusTheme(),
          builder: (context, child) => AppScope(
            controller: controller,
            child: MaintenanceGate(
              child: PrivacyShieldGate(
                lockService: controller.privacyLock,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
          home: StartupHelpGate(
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => _gate(controller),
            ),
          ),
        );
      },
    );
  }

  Widget _gate(AppController c) {
    switch (c.stage) {
      case Stage.boot:
        return BootScreen(error: c.bootError, onRetry: c.retryBoot);
      case Stage.terms:
        return const TermsScreen();
      case Stage.phone:
        return const PhoneScreen();
      case Stage.otp:
        return const OtpScreen();
      case Stage.name:
        return const NameScreen();
      case Stage.banned:
        return const BannedScreen();
      case Stage.home:
        return const HomeScreen();
    }
  }
}
