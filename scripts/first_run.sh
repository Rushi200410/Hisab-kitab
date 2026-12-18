#!/usr/bin/env bash
# One-command first run for Android: checks tools, configures Firebase, deploys rules,
# runs analyze + tests, builds the debug APK and installs it on a connected phone.
# Usage: bash scripts/first_run.sh <firebase-project-id> [--with-functions]
set -euo pipefail

PROJECT="${1:-}"
WITH_FUNCTIONS="${2:-}"
[ -n "$PROJECT" ] || { echo "Usage: bash scripts/first_run.sh <firebase-project-id> [--with-functions]"; exit 1; }

need() { command -v "$1" >/dev/null 2>&1 || { echo "MISSING: $1  ->  $2"; exit 1; }; }
need flutter     "install Flutter: https://docs.flutter.dev/get-started/install"
need firebase    "npm i -g firebase-tools"
need flutterfire "dart pub global activate flutterfire_cli   (and add ~/.pub-cache/bin to PATH)"

echo "== 1/7 flutter doctor (fix anything red before continuing) =="
flutter doctor

echo "== 2/7 dependencies =="
flutter pub get

echo "== 3/7 connect the app to Firebase project: $PROJECT =="
firebase login --reauth </dev/tty || true
flutterfire configure --project="$PROJECT" --platforms=android --yes

echo "== 4/7 deploy Firestore security rules =="
firebase deploy --only firestore:rules,firestore:indexes --project "$PROJECT"

if [ "$WITH_FUNCTIONS" = "--with-functions" ]; then
  echo "== 4b deploy Cloud Functions (needs Blaze plan + Anthropic key) =="
  (cd functions && npm install)
  firebase functions:secrets:set ANTHROPIC_API_KEY --project "$PROJECT"
  firebase deploy --only functions --project "$PROJECT"
else
  echo "(skipping Cloud Functions: groups/expenses/balances/UPI/export work without them;"
  echo " join-by-code, AI features, account deletion and server validation need them. Re-run with --with-functions later.)"
fi

echo "== 5/7 static analysis =="
flutter analyze

echo "== 6/7 tests =="
flutter test

echo "== 7/7 build debug APK =="
flutter build apk --debug
APK="build/app/outputs/flutter-apk/app-debug.apk"
echo "Built: $APK"

if command -v adb >/dev/null 2>&1 && [ "$(adb devices | grep -c -w device)" -ge 1 ]; then
  echo "Installing on connected phone..."
  adb install -r "$APK"
  echo "Done. Open 'Hisab-Kitab' on your phone."
else
  echo "No phone detected via adb. Copy $APK to your phone and open it (allow 'install unknown apps')."
fi
