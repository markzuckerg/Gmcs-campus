import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Privacy-First Smart Push Notification Service
/// - Lock-screen redaction ("New whisper on GMCS CAMPUS" vs full preview)
/// - Bundled notification channel preferences (Chitchats, DMs, Crush, Voice)
/// - Configurable DND Quiet Hours (e.g. 02:00 - 08:00 IST)
/// - FCM topic subscription synchronization
/// ----------------------------------------------------------------------------
class PushPreferences {
  const PushPreferences({
    this.redactLockScreen = true,
    this.quietHoursEnabled = true,
    this.quietStartHour = 2,
    this.quietEndHour = 8,
    this.dmAlerts = true,
    this.crushAlerts = true,
    this.voiceRoomAlerts = true,
    this.dailyPromptAlerts = true,
  });

  final bool redactLockScreen;
  final bool quietHoursEnabled;
  final int quietStartHour;
  final int quietEndHour;
  final bool dmAlerts;
  final bool crushAlerts;
  final bool voiceRoomAlerts;
  final bool dailyPromptAlerts;

  /// Returns true if the given hour (0-23) falls inside DND quiet hours.
  bool isInQuietHours(int hour24) {
    if (!quietHoursEnabled) return false;
    final h = hour24 % 24;
    if (quietStartHour < quietEndHour) {
      return h >= quietStartHour && h < quietEndHour;
    }
    return h >= quietStartHour || h < quietEndHour;
  }

  /// Formats a push title/body according to lock-screen redaction settings.
  ({String title, String body}) formatPayload({
    required String rawTitle,
    required String rawBody,
    required String channel,
  }) {
    if (!redactLockScreen) {
      return (title: rawTitle, body: rawBody);
    }
    switch (channel) {
      case 'crush':
        return (
          title: 'GMCS CAMPUS',
          body: 'Something secret just unlocked on your radar.',
        );
      case 'dm':
        return (
          title: 'GMCS CAMPUS',
          body: 'New private whisper waiting for you.',
        );
      case 'voice':
        return (
          title: 'GMCS CAMPUS',
          body: 'A campus Chai Table just went live.',
        );
      default:
        return (
          title: 'GMCS CAMPUS',
          body: 'New activity on campus.',
        );
    }
  }

  Map<String, dynamic> toMap() => {
        'redactLockScreen': redactLockScreen,
        'quietHoursEnabled': quietHoursEnabled,
        'quietStartHour': quietStartHour,
        'quietEndHour': quietEndHour,
        'dmAlerts': dmAlerts,
        'crushAlerts': crushAlerts,
        'voiceRoomAlerts': voiceRoomAlerts,
        'dailyPromptAlerts': dailyPromptAlerts,
      };

  PushPreferences copyWith({
    bool? redactLockScreen,
    bool? quietHoursEnabled,
    int? quietStartHour,
    int? quietEndHour,
    bool? dmAlerts,
    bool? crushAlerts,
    bool? voiceRoomAlerts,
    bool? dailyPromptAlerts,
  }) {
    return PushPreferences(
      redactLockScreen: redactLockScreen ?? this.redactLockScreen,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietStartHour: quietStartHour ?? this.quietStartHour,
      quietEndHour: quietEndHour ?? this.quietEndHour,
      dmAlerts: dmAlerts ?? this.dmAlerts,
      crushAlerts: crushAlerts ?? this.crushAlerts,
      voiceRoomAlerts: voiceRoomAlerts ?? this.voiceRoomAlerts,
      dailyPromptAlerts: dailyPromptAlerts ?? this.dailyPromptAlerts,
    );
  }
}

class SmartPushService extends ChangeNotifier {
  SmartPushService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    FirebaseMessaging? messaging,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _fcm = messaging ?? FirebaseMessaging.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final FirebaseMessaging _fcm;

  static const _kRedactKey = 'v5_push_redact';
  static const _kQuietKey = 'v5_push_quiet';
  static const _kQuietStartKey = 'v5_push_quiet_start';
  static const _kQuietEndKey = 'v5_push_quiet_end';

  PushPreferences _prefs = const PushPreferences();
  PushPreferences get prefs => _prefs;

  Future<void> init() async {
    final sp = await SharedPreferences.getInstance();
    _prefs = PushPreferences(
      redactLockScreen: sp.getBool(_kRedactKey) ?? true,
      quietHoursEnabled: sp.getBool(_kQuietKey) ?? true,
      quietStartHour: sp.getInt(_kQuietStartKey) ?? 2,
      quietEndHour: sp.getInt(_kQuietEndKey) ?? 8,
    );
    notifyListeners();
    await _syncTopics();
  }

  Future<void> updatePreferences(PushPreferences next) async {
    _prefs = next;
    notifyListeners();

    final sp = await SharedPreferences.getInstance();
    await sp.setBool(_kRedactKey, next.redactLockScreen);
    await sp.setBool(_kQuietKey, next.quietHoursEnabled);
    await sp.setInt(_kQuietStartKey, next.quietStartHour);
    await sp.setInt(_kQuietEndKey, next.quietEndHour);

    final uid = _auth.currentUser?.uid;
    if (uid != null && uid.isNotEmpty) {
      await _db.collection('users').doc(uid).set(
        {'pushPrefs': next.toMap()},
        SetOptions(merge: true),
      );
    }
    await _syncTopics();
  }

  Future<void> _syncTopics() async {
    try {
      if (_prefs.dailyPromptAlerts) {
        await _fcm.subscribeToTopic('campus_daily_prompt');
      } else {
        await _fcm.unsubscribeFromTopic('campus_daily_prompt');
      }
      if (_prefs.voiceRoomAlerts) {
        await _fcm.subscribeToTopic('campus_chai_table');
      } else {
        await _fcm.unsubscribeFromTopic('campus_chai_table');
      }
    } catch (_) {
      // Safe fallback when running on emulators/desktop without FCM channel.
    }
  }
}
