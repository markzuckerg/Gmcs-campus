import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/exceptions.dart';
import '../core/preferences.dart';
import '../models/models.dart';
import '../services/connectivity_monitor.dart';
import '../services/media_service.dart';
import '../services/privacy_lock_service.dart';
import '../services/repo.dart';
import '../services/smart_push_service.dart';
import '../services/voice_room_service.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

enum Stage { boot, terms, phone, otp, name, banned, home }

typedef RouteBuilder = Route<void>? Function(String target);

class AppController extends ChangeNotifier with WidgetsBindingObserver {
  AppController(this.repo) {
    WidgetsBinding.instance.addObserver(this);
    connectivity.addListener(_safeNotify);
  }

  final Repo repo;
  final ConnectivityMonitor connectivity = ConnectivityMonitor();
  final MediaService media = MediaService();
  final VoiceRoomService voiceRooms = VoiceRoomService();
  final PrivacyLockService privacyLock = PrivacyLockService();
  final SmartPushService smartPush = SmartPushService();
  RouteBuilder? routeBuilder;

  Stage stage = Stage.boot;
  String bootError = '';
  Profile? me;
  String phoneDigits = '';
  String? verificationId;
  int? resendToken;
  ConfirmationResult? _webConfirmation;

  String section = '';
  String? _pendingOpen;
  bool askedPermission = false;
  StreamSubscription<Profile?>? _meSub;
  Timer? _presenceTimer;
  bool _disposed = false;

  bool get isOwner => repo.isOwner;
  bool get isOffline => connectivity.isOffline;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      privacyLock.lockNow();
    }
    if (state == AppLifecycleState.resumed && stage == Stage.home) {
      unawaited(repo.touchPresence());
      if (me != null) unawaited(repo.updateDailyStreak(me!));
    }
  }

  void _startPresenceHeartbeat() {
    _presenceTimer?.cancel();
    unawaited(repo.touchPresence());
    _presenceTimer = Timer.periodic(const Duration(minutes: 3), (_) {
      if (!_disposed && stage == Stage.home) {
        unawaited(repo.touchPresence());
      }
    });
  }

  Future<void> start() async {
    if (!await CampusPreferences.termsAccepted()) {
      _setStage(Stage.terms);
      return;
    }
    await retryBoot();
  }

  Future<void> acceptTerms() async {
    await CampusPreferences.setTermsAccepted();
    await retryBoot();
  }

  Future<void> retryBoot() async {
    if (repo.uid == null) {
      _setStage(Stage.phone);
      return;
    }
    bootError = '';
    _setStage(Stage.boot);
    try {
      await enter();
    } catch (_) {
      bootError = "Can't reach campus. Check your connection.";
      _safeNotify();
      Future<void>.delayed(const Duration(seconds: 4), () {
        if (!_disposed && stage == Stage.boot && bootError.isNotEmpty) {
          retryBoot();
        }
      });
    }
  }

  Future<void> enter() async {
    bootError = '';
    final p = await repo.loadMe();
    me = p;
    _listenMe();
    if (p == null) {
      _setStage(Stage.name);
    } else if (p.banned) {
      _setStage(Stage.banned);
    } else {
      try {
        await repo.saveToken();
      } catch (_) {}
      unawaited(repo.updateDailyStreak(p));
      _startPresenceHeartbeat();
      _setStage(Stage.home);
    }
  }

  void _listenMe() {
    _meSub?.cancel();
    _meSub = repo.meStream().listen(
      (p) {
        me = p;
        if (p != null &&
            p.banned &&
            stage != Stage.banned &&
            stage != Stage.phone) {
          _presenceTimer?.cancel();
          _setStage(Stage.banned);
        } else if (p != null && !p.banned && stage == Stage.banned) {
          _startPresenceHeartbeat();
          _setStage(Stage.home);
        } else {
          _safeNotify();
        }
      },
      onError: (_) {},
    );
  }

  void _setStage(Stage next) {
    stage = next;
    if (next != Stage.home) {
      navigatorKey.currentState?.popUntil((r) => r.isFirst);
    }
    _safeNotify();
    if (next == Stage.home) _flushPending();
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  void goToName() => _setStage(Stage.name);
  void goToPhone() => _setStage(Stage.phone);

  Future<String?> sendOtp(String digits, {bool resend = false}) async {
    phoneDigits = digits;
    if (kIsWeb) {
      try {
        _webConfirmation =
            await FirebaseAuth.instance.signInWithPhoneNumber('+91$digits');
        verificationId = _webConfirmation?.verificationId;
        if (!resend) _setStage(Stage.otp);
        return null;
      } catch (e) {
        return humanError(e);
      }
    }

    final done = Completer<String?>();
    void finish(String? v) {
      if (!done.isCompleted) done.complete(v);
    }

    await FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: '+91$digits',
      timeout: const Duration(seconds: 60),
      forceResendingToken: resend ? resendToken : null,
      verificationCompleted: (credential) async {
        try {
          await FirebaseAuth.instance.signInWithCredential(credential);
          await enter();
          finish(null);
        } catch (e) {
          finish(humanError(e));
        }
      },
      verificationFailed: (e) => finish(humanError(e)),
      codeSent: (id, token) {
        verificationId = id;
        resendToken = token;
        if (!resend) _setStage(Stage.otp);
        finish(null);
      },
      codeAutoRetrievalTimeout: (id) {
        verificationId = id;
        if (!done.isCompleted) finish(null);
      },
    );
    return done.future;
  }

  Future<void> verifyCode(String code) async {
    if (kIsWeb) {
      final confirmation = _webConfirmation;
      if (confirmation == null) {
        throw const CampusException('Ask for a new code.');
      }
      await confirmation.confirm(code);
      await enter();
      return;
    }
    final id = verificationId;
    if (id == null) throw const CampusException('Ask for a new code.');
    final credential =
        PhoneAuthProvider.credential(verificationId: id, smsCode: code);
    await FirebaseAuth.instance.signInWithCredential(credential);
    await enter();
  }

  Future<void> signInWithEmail(String email, String password) async {
    await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await enter();
  }

  Future<void> signUpWithEmail(String email, String password) async {
    await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await enter();
  }

  Future<void> logOut() async {
    _presenceTimer?.cancel();
    await repo.signOut();
    await _meSub?.cancel();
    me = null;
    verificationId = null;
    _webConfirmation = null;
    _setStage(Stage.phone);
  }

  Future<void> afterAccountDeleted() async {
    _presenceTimer?.cancel();
    await _meSub?.cancel();
    me = null;
    verificationId = null;
    _webConfirmation = null;
    _setStage(Stage.phone);
  }

  void openFromOutside(String target) {
    _pendingOpen = target;
    if (stage == Stage.home) _flushPending();
  }

  void _flushPending() {
    final target = _pendingOpen;
    if (target == null) return;
    _pendingOpen = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final nav = navigatorKey.currentState;
      if (nav == null) return;
      nav.popUntil((r) => r.isFirst);
      final route = routeBuilder?.call(target);
      if (route != null) nav.push(route);
    });
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    connectivity.removeListener(_safeNotify);
    voiceRooms.dispose();
    privacyLock.dispose();
    smartPush.dispose();
    connectivity.dispose();
    media.dispose();
    _presenceTimer?.cancel();
    _meSub?.cancel();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppController> {
  const AppScope({
    super.key,
    required AppController controller,
    required super.child,
  }) : super(notifier: controller);

  static AppController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppController read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
