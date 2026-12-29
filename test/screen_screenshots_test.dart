@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gmcs_campus/core/theme.dart';
import 'package:gmcs_campus/models/models.dart';
import 'package:gmcs_campus/screens/after_hours_screen.dart';
import 'package:gmcs_campus/screens/ama_screens.dart';
import 'package:gmcs_campus/screens/auth_screens.dart';
import 'package:gmcs_campus/screens/campus_pulse_screen.dart';
import 'package:gmcs_campus/screens/chai_table_screen.dart';
import 'package:gmcs_campus/screens/chitchat_screen.dart';
import 'package:gmcs_campus/screens/confession_screens.dart';
import 'package:gmcs_campus/screens/crush_radar_screen.dart';
import 'package:gmcs_campus/screens/home_screen.dart';
import 'package:gmcs_campus/screens/karma_vault_screen.dart';
import 'package:gmcs_campus/screens/marketplace_screen.dart';
import 'package:gmcs_campus/screens/notes_and_attendance_screens.dart';
import 'package:gmcs_campus/screens/owner_dashboard_screen.dart';
import 'package:gmcs_campus/screens/popup_rooms_screen.dart';
import 'package:gmcs_campus/screens/privacy_and_push_settings_screen.dart';
import 'package:gmcs_campus/screens/profile_screen.dart';
import 'package:gmcs_campus/screens/quiz_and_capsule_screens.dart';
import 'package:gmcs_campus/screens/startup_help_screen.dart';
import 'package:gmcs_campus/screens/strangers_screens.dart';
import 'package:gmcs_campus/screens/v5_hub_integration.dart';
import 'package:gmcs_campus/screens/v6_hub_deck.dart';
import 'package:gmcs_campus/services/privacy_lock_service.dart';
import 'package:gmcs_campus/services/repo.dart';
import 'package:gmcs_campus/services/smart_push_service.dart';
import 'package:gmcs_campus/services/voice_room_service.dart';
import 'package:gmcs_campus/state/app_state.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _phone = Size(390, 844);

class _ScreenshotFirebaseApp extends MockFirebaseApp {
  CoreFirebaseOptions get _options => CoreFirebaseOptions(
        apiKey: 'demo',
        projectId: 'demo',
        appId: '1:1:android:demo',
        messagingSenderId: '1',
        storageBucket: 'demo.appspot.com',
      );

  @override
  Future<CoreInitializeResponse> initializeApp(
    String appName,
    CoreFirebaseOptions initializeAppRequest,
  ) async {
    return CoreInitializeResponse(
      name: appName,
      options: _options,
      pluginConstants: {},
    );
  }

  @override
  Future<List<CoreInitializeResponse>> initializeCore() async {
    return [
      CoreInitializeResponse(
        name: defaultFirebaseAppName,
        options: _options,
        pluginConstants: {},
      ),
    ];
  }
}

Future<void> _loadFont(String family, String asset) async {
  final loader = FontLoader(family)..addFont(rootBundle.load(asset));
  await loader.load();
}

Future<void> _loadSdkFont(String family, String path) async {
  final bytes = await File(path).readAsBytes();
  final loader = FontLoader(family)
    ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    TestFirebaseCoreHostApi.setUp(_ScreenshotFirebaseApp());
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.llfbandit.record/messages'),
      (call) async => null,
    );
    await Firebase.initializeApp();
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('en');
    await _loadFont('Outfit', 'assets/fonts/Outfit-Regular.ttf');
    await _loadFont('Outfit_regular', 'assets/fonts/Outfit-Regular.ttf');
    await _loadFont('Outfit_500', 'assets/fonts/Outfit-Medium.ttf');
    await _loadFont('Outfit_600', 'assets/fonts/Outfit-SemiBold.ttf');
    await _loadFont('Outfit_700', 'assets/fonts/Outfit-Bold.ttf');
    await _loadFont('Fraunces', 'assets/fonts/Fraunces-SemiBold.ttf');
    await _loadFont('Fraunces_regular', 'assets/fonts/Fraunces-Regular.ttf');
    await _loadFont('Fraunces_600', 'assets/fonts/Fraunces-SemiBold.ttf');
    await _loadFont('Fraunces_700', 'assets/fonts/Fraunces-Bold.ttf');
    const fonts = '/opt/flutter/bin/cache/artifacts/material_fonts';
    await _loadSdkFont('Roboto', '$fonts/Roboto-Regular.ttf');
    await _loadSdkFont('MaterialIcons', '$fonts/MaterialIcons-Regular.otf');
    Directory('screenshots').createSync(recursive: true);
  });

  testWidgets('capture every campus screen at phone size', (tester) async {
    tester.view.physicalSize = _phone;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = AppController(Repo());
    controller.stage = Stage.home;
    controller.me = const Profile(
      uid: 'screenshot-user',
      fakeName: 'Night Owl',
      alertsOn: true,
      banned: false,
    );
    final voice = VoiceRoomService();
    final lock = PrivacyLockService();
    final push = SmartPushService();
    final post = Post(
      id: 'p1',
      text: 'Placeholder confession',
      tag: 'tea',
      replyCount: 0,
      relateCount: 0,
      createdAt: DateTime.utc(2026, 1, 1),
    );
    final ama = AmaThread(
      id: 'ama1',
      hostUid: 'host',
      hostName: 'Host',
      title: 'Ask the host',
      answeredCount: 0,
      createdAt: DateTime.utc(2026, 1, 1),
    );

    final screens = <String, Widget>{
      '00_startup_help': StartupHelpScreen(onNext: () {}),
      '01_boot': const BootScreen(),
      '02_terms': const TermsScreen(),
      '03_phone': const PhoneScreen(),
      '04_otp': const OtpScreen(),
      '05_name': const NameScreen(),
      '06_banned': const BannedScreen(),
      '07_home': const HomeScreen(),
      '08_chitchat': const ChitchatScreen(),
      '09_confessions': const ConfessionsScreen(),
      '10_replies': RepliesScreen(post: post, mine: false),
      '11_strangers': const StrangersScreen(),
      '12_dm': const DmScreen(otherUid: 'peer', otherName: 'Stargazer'),
      '13_profile': const ProfileScreen(),
      '14_after_hours': const AfterHoursScreen(),
      '15_owner_dashboard': const OwnerDashboardScreen(),
      '16_privacy_push': PrivacyAndPushSettingsScreen(
        lockService: lock,
        pushService: push,
      ),
      '17_crush_radar': const CrushRadarScreen(
        myUid: 'screenshot-user',
        myFakeName: 'Night Owl',
      ),
      '18_campus_pulse': const CampusPulseScreen(),
      '19_popup_rooms': const PopupRoomsScreen(
        myUid: 'screenshot-user',
        myFakeName: 'Night Owl',
      ),
      '20_popup_room_chat': const PopupRoomChatScreen(
        roomId: 'room1',
        roomTitle: 'Library steps',
        myUid: 'screenshot-user',
        myFakeName: 'Night Owl',
      ),
      '21_chai_table_lobby': ChaiTableLobbyScreen(
        voiceService: voice,
        myUid: 'screenshot-user',
        myFakeName: 'Night Owl',
      ),
      '22_chai_table_stage': ChaiTableStageScreen(
        voiceService: voice,
        roomId: 'chai1',
        initialTitle: '2 AM Hostel Chai',
        myUid: 'screenshot-user',
      ),
      '23_karma_vault': const KarmaVaultScreen(),
      '24_v5_hub': Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: V5HomeDeck(
              myUid: 'screenshot-user',
              myFakeName: 'Night Owl',
              voiceService: voice,
              lockService: lock,
              pushService: push,
            ),
          ),
        ),
      ),
      '25_notes_vault': const NotesVaultScreen(
        myUid: 'screenshot-user',
        myFakeName: 'Night Owl',
      ),
      '26_attendance': const AttendanceCalculatorScreen(),
      '27_marketplace': const CampusMarketplaceScreen(
        myUid: 'screenshot-user',
        myFakeName: 'Night Owl',
      ),
      '28_quiz': const MidnightQuizDuelScreen(myFakeName: 'Night Owl'),
      '29_time_capsule': const TimeCapsuleScreen(),
      '30_ama_feed': const AmaFeedScreen(),
      '31_ama_detail': AmaDetailScreen(ama: ama),
      '32_v6_hub': const Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(20),
            child: V6CampusSurvivalDeck(
              myUid: 'screenshot-user',
              myFakeName: 'Night Owl',
            ),
          ),
        ),
      ),
    };

    for (final entry in screens.entries) {
      // ignore: avoid_print
      print('capturing ${entry.key}');
      final key = GlobalKey();
      try {
        await tester.pumpWidget(
          AppScope(
            controller: controller,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: campusTheme(),
              home: RepaintBoundary(key: key, child: entry.value),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        while (tester.takeException() != null) {}
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final bytes = await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          return image.toByteData(format: ui.ImageByteFormat.png);
        });
        File('screenshots/${entry.key}.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
      } catch (error) {
        // ignore: avoid_print
        print('screenshot ${entry.key} failed: $error');
      }
    }

    controller.dispose();
  });
}
