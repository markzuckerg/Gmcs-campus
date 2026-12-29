import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class CampusNotifications {
  static final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  static void Function(String target)? _onOpen;
  static String Function()? _currentSection;

  static Future<void> init({
    required void Function(String target) onOpen,
    required String Function() currentSection,
    required Future<void> Function(String token) onTokenRefresh,
  }) async {
    _onOpen = onOpen;
    _currentSection = currentSection;

    const android = AndroidInitializationSettings('@drawable/ic_stat_campus');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _local.initialize(
      const InitializationSettings(android: android, iOS: ios),
      onDidReceiveNotificationResponse: (response) {
        final target = response.payload;
        if (target != null && target.isNotEmpty) _onOpen?.call(target);
      },
    );

    final androidImpl = _local.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.createNotificationChannel(
      const AndroidNotificationChannel(
        'campus_dm',
        'Stranger messages',
        importance: Importance.high,
      ),
    );
    await androidImpl?.createNotificationChannel(
      const AndroidNotificationChannel(
        'campus_room',
        'Rooms',
        importance: Importance.low,
      ),
    );

    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
      alert: false,
      badge: false,
      sound: false,
    );
    FirebaseMessaging.onMessage.listen(_foreground);
    FirebaseMessaging.onMessageOpenedApp.listen((m) {
      final t = _routeTarget(m.data);
      if (t.isNotEmpty) _onOpen?.call(t);
    });
    FirebaseMessaging.instance.onTokenRefresh.listen((token) {
      onTokenRefresh(token);
    });

    final initial = await FirebaseMessaging.instance.getInitialMessage();
    final t = _routeTarget(initial?.data ?? const <String, dynamic>{});
    if (t.isNotEmpty) _onOpen?.call(t);
  }

  static String _routeTarget(Map<String, dynamic> data) {
    final open = data['open'];
    if (open is String && open.isNotEmpty) return open;
    final target = data['target'];
    if (target is String && target.isNotEmpty) return target;
    return '';
  }

  static Future<void> requestPermission() async {
    try {
      await FirebaseMessaging.instance.requestPermission();
      await _local
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      await _local
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (_) {}
  }

  static Future<void> _foreground(RemoteMessage m) async {
    final target = _routeTarget(m.data);
    if (target.isNotEmpty && _currentSection?.call() == target) return;
    final isDm = m.data['channel'] == 'dm';
    final n = m.notification;
    await _local.show(
      m.hashCode,
      n?.title ?? 'GMCS CAMPUS',
      n?.body ?? '',
      NotificationDetails(
        android: AndroidNotificationDetails(
          isDm ? 'campus_dm' : 'campus_room',
          isDm ? 'Stranger messages' : 'Rooms',
          importance: isDm ? Importance.high : Importance.low,
          priority: isDm ? Priority.high : Priority.low,
          icon: '@drawable/ic_stat_campus',
        ),
        iOS: DarwinNotificationDetails(presentSound: isDm),
      ),
      payload: target,
    );
  }
}
