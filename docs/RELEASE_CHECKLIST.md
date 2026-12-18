# Hisab-Kitab – release checklist

Work top to bottom. Items marked ⚠ are store-rejection or data-loss risks.

## 0. Verify the build (never done in the authoring environment)
- [ ] `flutter pub get && flutter analyze` – fix anything it reports
- [ ] `flutter test`
- [ ] `cd rules-tests && npm install` then `firebase emulators:exec --only firestore --project demo-hisabkitab "cd rules-tests && npm test"`
- [ ] Manual test on a **real Android and a real iPhone** (see §6)

## 1. Firebase project hygiene
- [ ] Separate Firebase projects for **dev** and **prod** (`flutterfire configure` once per project)
- [ ] ⚠ Deploy `firestore.rules` to prod (`firebase deploy --only firestore`) – never leave test-mode rules
- [ ] Set a **budget alert** in Google Cloud Billing (e.g. ₹500) – the AI functions are the only variable cost
- [ ] Enable **Firestore daily backups / PITR** (Firestore → Disaster recovery) – a solo-dev app has no other safety net
- [ ] **App Check:** register Play Integrity (Android) and App Attest/DeviceCheck (iOS) in the console, run the app, confirm requests show as verified, then set `ENFORCE_APPCHECK=true` in `functions/.env` and redeploy; enable enforcement for Firestore in the console
- [ ] Authentication → Settings: enable **email enumeration protection**; consider requiring email verification before group creation
- [ ] Anthropic key: set a **monthly spend limit** on the key; rotate with `firebase functions:secrets:set ANTHROPIC_API_KEY`

## 2. Crash reporting
- [ ] Add `firebase_crashlytics`, follow its Android/iOS setup, and call `FirebaseCrashlytics.instance.recordError(error, stack)` inside `_reportError` in `lib/main.dart`

## 3. Legal & store requirements
- [ ] Host a privacy policy (start from `docs/PRIVACY_POLICY_TEMPLATE.md`), put the URL in `lib/core/app_config.dart`
- [ ] ⚠ **Account deletion** is built in (Profile → Delete account). Apple requires it; Google Play requires you to also supply a **web URL** for deletion requests in the Data Safety form – a page with your support email is enough
- [ ] Play Console **Data safety** form: collects name, email, optional phone/UPI ID, financial info (expense data); data is encrypted in transit; users can request deletion; shares expense text with an AI provider for the two AI features
- [ ] App Store **privacy nutrition labels**: contact info, user content, identifiers; "linked to user"; not used for tracking
- [ ] Apple: if you ever add Google sign-in you must also offer Sign in with Apple

## 4. App identity
- [ ] Final application id / bundle id (changing it later means a new app) – `flutter create --org ...`
- [ ] App name, icon (`flutter_launcher_icons`), splash (`flutter_native_splash`)
- [ ] Android: min SDK follows Flutter's default (24); iOS (optional): deployment target 13+

## 5. Android signing & build
- [ ] Create an upload keystore and `android/key.properties` exactly as in `docs/ANDROID_BUILD.md`; back up the .jks **and** both passwords
- [ ] `flutter build appbundle --release` (Play) or `flutter build apk --release` (direct sharing)
- [ ] Add your SHA-1/SHA-256 release fingerprints to the Firebase Android app (needed for App Check Play Integrity)

## 6. iOS build
- [ ] Apple Developer account; create the App ID with the **App Attest** capability
- [ ] `flutter build ipa --release`, upload via Xcode/Transporter, distribute with TestFlight

## 7. Manual test script (do each on both platforms, once with airplane mode on)
1. Sign up, sign out, sign in, password reset
2. Create group, add 2 guests, add yourself + guests as payers
3. **Airplane mode:** add 3 expenses (one each of Equal / Exact / % / Shares), edit one, delete one → cloud badges visible → turn network on → badges clear, data identical on a second phone
4. Second phone: join with code, **claim a guest** – past expenses now show under the new account
5. Balances: verify by hand against the settle-up plan
6. Settle via UPI (real UPI app installed) → return → Record payment → plan updates
7. Export PDF + CSV, open in WhatsApp / Excel
8. AI summary + AI smart entry (online); confirm graceful message when offline
9. Delete account on a throwaway user; confirm other members still see the guest and correct balances

## 8. Rollout
- [ ] Android: Play **internal testing** track → friends → production
- [ ] iOS: TestFlight external group
- [ ] Watch Firestore usage + Functions logs + Crashlytics for the first week
