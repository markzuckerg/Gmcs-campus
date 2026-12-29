#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "==> 1/5 Running GMCS CAMPUS v6.5.1 Flutter analyze & unit tests..."
flutter pub get
flutter analyze --fatal-infos
flutter test

echo "==> 2/5 Checking Cloud Functions syntax and unit tests..."
node --check backend/functions_index.js
node --check backend/functions_v5_extensions.js
node --check backend/functions_v6_extensions.js
node --check backend/ist.js
(cd backend && npm install --package-lock=false && npm run test:unit)

echo "==> 3/5 Building signed Android release app bundle (.aab)..."
if [[ ! -f android/key.properties ]]; then
  echo "android/key.properties is missing. Copy android/key.properties.example and point it at your upload keystore."
  exit 1
fi
if [[ ! -f android/app/google-services.json ]]; then
  echo "android/app/google-services.json is missing. Run flutterfire configure or download it from the Firebase console."
  exit 1
fi
if [[ ! -f firebase_env.json ]]; then
  echo "firebase_env.json is missing. Copy firebase_env.json.example and fill in the Firebase app values."
  exit 1
fi
flutter build appbundle --release --dart-define-from-file=firebase_env.json

echo "==> 4/5 Deploying Firestore rules, indexes, Storage rules & Cloud Functions..."
firebase deploy --only firestore:rules,firestore:indexes,storage,functions

echo "==> 5/5 GMCS CAMPUS v6.5.1 production deploy complete."
