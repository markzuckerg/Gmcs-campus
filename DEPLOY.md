# Deploy GMCS CAMPUS v6.5.1

This app is a Flutter client plus Firebase (Auth, Firestore, Storage, Cloud Functions in `asia-south1`). Do not commit real API keys, `google-services.json`, `GoogleService-Info.plist`, keystores, `key.properties`, or service-account JSON.

## Prerequisites

- Flutter 3.50.4 (stable) and a matching Android SDK
- For iOS: a Mac with Xcode 16 or newer, CocoaPods (`sudo gem install cocoapods`), and an Apple Developer team
- Node.js 20
- Firebase CLI (`npm install -g firebase-tools`) logged into the Firebase project that will host the app. The current CLI needs JDK 25 for the Firestore emulator.
- A Firebase project with Phone Auth, Firestore, Storage, Cloud Functions, Cloud Messaging, App Check, Crashlytics, and Remote Config enabled
- Android package / iOS bundle id: `com.gmcs.campus`
- An APNs authentication key uploaded to Firebase Cloud Messaging, required for iOS push and for Firebase Phone Auth silent verification

## 1. Point the client at your Firebase project

```bash
dart pub global activate flutterfire_cli
flutterfire configure --project=YOUR_PROJECT_ID --platforms=android,ios
```

`flutterfire configure` writes `android/app/google-services.json` and `ios/Runner/GoogleService-Info.plist`. Both stay gitignored.

The Dart Firebase options are also read from `--dart-define` values. Copy `firebase_env.json.example` to `firebase_env.json`, fill in the values from the Firebase console, and run:

```bash
flutter run --dart-define-from-file=firebase_env.json
```

## 2. Android release signing

```bash
cp android/key.properties.example android/key.properties
```

Edit `android/key.properties` so `storeFile` points at your upload keystore. Release builds without that file fall back to the debug keystore so CI can still produce an APK.

## 3. Deploy rules, indexes, storage, and functions

```bash
firebase login
firebase use YOUR_PROJECT_ID
chmod +x scripts/deploy_firebase.sh
./scripts/deploy_firebase.sh
```

The script runs Flutter analyze/tests, checks the Cloud Functions modules, builds a release app bundle, and deploys:

- `backend/firestore.rules`
- `backend/firestore.indexes.json`
- `backend/storage.rules`
- Cloud Functions from `backend/` (`functions_index.js`)

## 4. Grant the owner admin claim

```bash
GOOGLE_APPLICATION_CREDENTIALS=/path/to/serviceAccount.json \
  node scripts/grant_admin_claim.js YOUR_FIREBASE_UID
```

Admin access is the custom claim `admin: true`. Do not commit the service-account file.

## 5. Install on an Android device

```bash
flutter build apk --release --dart-define-from-file=firebase_env.json
```

Install the APK from `build/app/outputs/flutter-apk/`. Phone OTP uses the `+91` country code.

## 6. iOS build, TestFlight, and App Store

iOS compilation requires macOS and Xcode. This Linux workspace can edit and review `ios/`, but it cannot produce an `.ipa`.

1. Register the iOS app in Firebase with bundle id `com.gmcs.campus`.
2. Download `GoogleService-Info.plist` into `ios/Runner/GoogleService-Info.plist`. Do not commit it. A template is at `ios/Runner/GoogleService-Info.plist.example`.
3. Put the same values in `firebase_env.json`, including `FIREBASE_IOS_APP_ID`. If the iOS API key differs from the Android key, set `FIREBASE_IOS_API_KEY` as well.
4. In the Apple Developer portal, enable Push Notifications and the Push Notifications capability for `com.gmcs.campus`. Upload the APNs key to Firebase.
5. Disable Swift Package Manager for this app so CocoaPods links WebRTC, recording, local notifications, and secure storage:

```bash
flutter config --no-enable-swift-package-manager
flutter pub get
cd ios
pod install
cd ..
```

6. Open `ios/Runner.xcworkspace` in Xcode, select the Runner target, set your Team, and confirm the bundle id is `com.gmcs.campus`.
7. Build a release archive:

```bash
flutter build ipa --release --dart-define-from-file=firebase_env.json --export-options-plist=ios/ExportOptions.plist
```

Replace `YOUR_TEAM_ID` in `ios/ExportOptions.plist` first. The `.ipa` is written under `build/ios/ipa/`.

8. Upload to TestFlight with Xcode Organizer, Transporter, or:

```bash
xcrun altool --upload-app --type ios --file build/ios/ipa/*.ipa --apiKey YOUR_KEY_ID --apiIssuer YOUR_ISSUER_ID
```

9. In App Store Connect, add the privacy answers that match `ios/Runner/PrivacyInfo.xcprivacy`: phone number for sign-in, photos, and audio. The app uses the camera, microphone, photo library, Face ID, Bluetooth headsets, and remote notifications.

Unsigned CI builds use:

```bash
flutter build ios --no-codesign --dart-define-from-file=firebase_env.json
```

## 7. Flutter Web on GitHub Pages

The GitHub Actions workflow `.github/workflows/pages.yml` builds Flutter Web and publishes it to `https://markzuckerg.github.io/Gmcs-campus/` on every push to `main`.

In the Firebase console for `gmcs-campus-sgr`:

1. Enable **Email/Password** authentication. Phone Auth can stay on, but real SMS needs the Blaze plan.
2. Add `markzuckerg.github.io` to Authentication → Settings → Authorized domains.
3. Enable Cloud Firestore. Enable Storage if students should send photos and voice notes.
4. In GitHub, set Settings → Pages → Source to **GitHub Actions**.

Local web build:

```bash
flutter build web --release --base-href /Gmcs-campus/ \
  --dart-define=FIREBASE_API_KEY=... \
  --dart-define=FIREBASE_WEB_APP_ID=... \
  --dart-define=FIREBASE_MESSAGING_SENDER_ID=... \
  --dart-define=FIREBASE_PROJECT_ID=gmcs-campus-sgr \
  --dart-define=FIREBASE_STORAGE_BUCKET=gmcs-campus-sgr.firebasestorage.app
```

## Local verification

```bash
flutter pub get
flutter analyze --fatal-infos
flutter test
flutter build apk --debug --dart-define-from-file=firebase_env.json
# On a Mac only:
# flutter build ios --no-codesign --dart-define-from-file=firebase_env.json

cd backend
npm install
node --check functions_index.js
node --check functions_v5_extensions.js
node --check functions_v6_extensions.js
npm run test:unit
cd ..
npx firebase-tools emulators:exec --only firestore "npm --prefix backend run test:rules"
```
