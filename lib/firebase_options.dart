// Configured via `flutterfire configure` or `--dart-define-from-file=firebase_env.json`.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

class DefaultFirebaseOptions {
  static const String _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const String _iosApiKey =
      String.fromEnvironment('FIREBASE_IOS_API_KEY');
  static const String _androidAppId =
      String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const String _iosAppId = String.fromEnvironment('FIREBASE_IOS_APP_ID');
  static const String _senderId =
      String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  static const String _projectId =
      String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const String _bucket =
      String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  static const String _webAppId = String.fromEnvironment('FIREBASE_WEB_APP_ID');

  static FirebaseOptions get currentPlatform {
    if (_projectId.isEmpty || _apiKey.isEmpty) {
      throw StateError(
        'FirebaseOptions not configured. Run `flutterfire configure` or pass --dart-define-from-file.',
      );
    }
    if (kIsWeb) {
      if (_webAppId.isEmpty) {
        throw StateError('FIREBASE_WEB_APP_ID is required on Web.');
      }
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        if (_androidAppId.isEmpty) {
          throw StateError('FIREBASE_ANDROID_APP_ID is required on Android.');
        }
        return android;
      case TargetPlatform.iOS:
        if (_iosAppId.isEmpty) {
          throw StateError('FIREBASE_IOS_APP_ID is required on iOS.');
        }
        return ios;
      default:
        throw UnsupportedError('Only Android and iOS are supported.');
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: _apiKey,
    appId: _androidAppId,
    messagingSenderId: _senderId,
    projectId: _projectId,
    storageBucket: _bucket,
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: _iosApiKey == '' ? _apiKey : _iosApiKey,
    appId: _iosAppId,
    messagingSenderId: _senderId,
    projectId: _projectId,
    storageBucket: _bucket,
    iosBundleId: 'com.gmcs.campus',
  );

  /// Web, including GitHub Pages, uses FIREBASE_WEB_APP_ID.
  static FirebaseOptions get web => const FirebaseOptions(
        apiKey: _apiKey,
        appId: _webAppId,
        messagingSenderId: _senderId,
        projectId: _projectId,
        storageBucket: _bucket,
        authDomain: '$_projectId.firebaseapp.com',
      );
}
