# GMCS CAMPUS v6.5.1

Anonymous campus social app for GMCS: chitchats, confessions, stranger DMs, After Hours, Chai Table voice rooms, Crush Radar, notes, quizzes, and time capsules.

See [DEPLOY.md](DEPLOY.md) for Firebase setup, signing, GitHub Pages, and the exact deploy commands.

Live web app: [https://markzuckerg.github.io/Gmcs-campus/](https://markzuckerg.github.io/Gmcs-campus/)

On the free Firebase Spark plan, sign in with **Email** on the login screen. Phone OTP needs SMS, which requires the Blaze plan.

## Quick start

```bash
flutter pub get
flutter run --dart-define-from-file=firebase_env.json
```

Create `firebase_env.json` from `firebase_env.json.example`. Before a device run, add `android/app/google-services.json` and `ios/Runner/GoogleService-Info.plist` from your Firebase project. iOS builds also need `pod install` inside `ios/` on a Mac.

Web:

```bash
flutter run -d chrome --dart-define-from-file=firebase_env.json
```
