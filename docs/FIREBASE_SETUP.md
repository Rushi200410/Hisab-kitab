# Firebase setup (do this in YOUR Firebase account; nothing here is deployed for you)

Use **two projects**: `hisabkitab-dev` (testing) and `hisabkitab-prod` (your friends). Repeat the steps for each.

## 1. Create the project and database
1. console.firebase.google.com → Add project. Upgrade to the **Blaze** plan (Cloud Functions need it; a friends-only app costs pennies). Set a **budget alert** (Billing → Budgets & alerts, e.g. ₹500).
2. **Build → Firestore Database → Create database**, production mode.
   **Pick the region `asia-south1` (Mumbai).** The Cloud Functions in `functions/index.js` run in `asia-south1`, and Firestore *triggers* (`validateExpense`, `validateSettlement`) must be in the same region as the database. If you choose another region, change `region` in `setGlobalOptions` **and** in the Dart services (`ai_service.dart`, `invite_service.dart`, `account_service.dart`).
3. **Build → Authentication → Sign-in method → Email/Password → Enable.** Enable *email enumeration protection* under Settings.

## 2. Connect the Flutter app (Android)
```bash
npm i -g firebase-tools && dart pub global activate flutterfire_cli
firebase login
flutterfire configure --project=<your-project-id> --platforms=android   # add ios later if you want it
```
This overwrites `lib/firebase_options.dart` and creates `android/app/google-services.json`.
It also adds the **Google Services** Gradle plugin (and the Crashlytics plugin) to `android/settings.gradle.kts` / `android/app/build.gradle.kts`.
✔ Verify both files now mention `com.google.gms.google-services`; if not, add it as shown in the FlutterFire docs. (This is the one Gradle step that depends on your project, which is why it isn't pre-filled.)

`android/app/google-services.json` and `lib/firebase_options.dart` contain *identifiers*, not secrets, but keep them out of public repos anyway.

## 3. Deploy rules and functions
```bash
firebase use <your-project-id>
firebase deploy --only firestore:rules,firestore:indexes
cd functions && npm install && cd ..
firebase functions:secrets:set ANTHROPIC_API_KEY        # paste your key; stored in Secret Manager
cp functions/.env.example functions/.env                  # edit limits if you like
firebase deploy --only functions
```
Functions deployed: `tripSummary`, `parseExpense`, `previewGroup`, `joinGroup`, `deleteAccount`, `validateExpense`, `validateSettlement`.
Set a **monthly spend limit** on the Anthropic key in the Anthropic console.

## 4. App Check (blocks requests from anything but your real app)
1. Firebase console → App Check → register the **Android app** with **Play Integrity** (add your release SHA-256 once you have a keystore, see ANDROID_BUILD.md).
2. Run a debug build: the log prints an *App Check debug token*; register it in the console (App Check → Apps → Manage debug tokens) so your own debug builds work.
3. Watch *App Check → APIs* until Firestore and Authentication show ~100% verified requests, then click **Enforce**.
4. Set `ENFORCE_APPCHECK=true` in `functions/.env` and redeploy functions.

## 5. Crashlytics
Console → Crashlytics → Enable. Release builds then report crashes automatically (`lib/main.dart` wires the error handlers; debug builds are excluded).

## 6. Backups (do this before real use)
```bash
gcloud firestore databases update --database='(default)' --enable-pitr          # 7-day point-in-time recovery
gcloud firestore backups schedules create --database='(default)' --recurrence=daily --retention=14d
```

## 7. Verify security rules locally (needs Java + Firebase CLI; downloads the emulator)
```bash
cd rules-tests && npm install && cd ..
firebase emulators:exec --only firestore --project demo-hisabkitab "cd rules-tests && npm test"
```

## What stays in YOUR hands
Firebase project ownership & billing, the Anthropic API key, the Play Integrity/SHA fingerprints, the signing keystore, the privacy-policy URL. None of these are invented or stored in this repository.
