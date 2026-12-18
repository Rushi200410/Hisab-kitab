# Hisab-Kitab: implementation & verification report

_Environment limits that shaped this report:_ the authoring sandbox could reach GitHub, npm, PyPI and conda only. **pub.dev, the Flutter engine artifacts, Gradle/Maven and the Android SDK were unreachable**, so the Flutter app could not be run or built into an APK, and the Firestore emulator (needed to *execute* rules tests) could not be downloaded. A real Dart 3.14.3 SDK (conda-forge) and Node 22 were available. In a later pass the real Flutter framework and plugin **sources were assembled from GitHub** (see §2a), which made a genuine type-check of the whole app possible.

## 1. What was audited and changed (this iteration)

| Area | Change |
|---|---|
| Financial integrity | **New server-side validation** (`functions/validation.js` + Firestore triggers `validateExpense`/`validateSettlement`): payers/splits must be positive integers summing exactly to the total, members must belong to the group, settlements need distinct members. Violations are flagged `invalid` (field writable only by the server: rules forbid clients setting it); clients exclude flagged records from balances and show a warning. |
| Edit conflicts / duplicates | **Optimistic concurrency** via `rev`: rules require `rev == previous + 1` (create: `1`), so a stale offline edit is rejected instead of overwriting a friend's change, and the user is told. Client-generated document ids make retried writes idempotent (no duplicate expenses). |
| Guest claiming | Claims are server-side only; email/phone-locked guests need a matching verified email/profile phone; already-claimed or non-guest members cannot be claimed; every claim is audited (`claimedBy`, `claimedAt`, `claimMode: verified/open`). Invite lookups are **rate-limited** (30/hour/user) against code guessing. |
| Groups | **Archive/unarchive** (creator only, enforced by rules): read-only, history kept. Member removal is *deliberately not offered* (it would corrupt history); the safe equivalent is archiving, plus anonymisation on account deletion. |
| Account deletion | Memberships become anonymous guests (balances preserved); profile + sub-collections recursively deleted; groups left with no account holder are deleted; auth user deleted. |
| Rules hardening | Size/type caps, split-type enum, `rev` rules, archive rules, server-owned flags, immutable history, no hard deletes, member `uid` immutable from clients. |
| Split calculator | **Bug found by new property tests and fixed:** negative inputs were accepted if the sum matched. |
| PDF | Bundled Noto Sans (₹ glyph verified present) + Noto Sans Devanagari fallback; amounts now print as ₹. Emoji are not covered (documented). |
| CSV | Formula-injection guard extracted to `core/csv_safety.dart`, now also covers tab/CR/newline and leading-whitespace tricks. |
| Observability | Crashlytics wired into Flutter/zone/platform error handlers (release only); failed background writes surface to the user. |
| Android | Complete `android/` project from Flutter's current stable templates (AGP 9.3.1, Gradle 9.5.0, Kotlin 2.4.20, SDK 36), app id `com.kaizencoders.hisabkitab`, INTERNET permission, UPI `<queries>`, launcher + adaptive icon, Android 12 splash, `key.properties` release signing (falls back to debug key, with a warning), `allowBackup=false`. |
| Startup | Missing Firebase config shows a clear setup screen instead of a blank crash. |
| Docs/CI | `FIREBASE_SETUP.md`, `ANDROID_BUILD.md`, `RELEASE_CHECKLIST.md`, privacy-policy template, GitHub Actions (format, analyze, test, functions tests, rules tests, APK build). |

## 2a. Static type-check against the real framework (new)

`dart analyze lib test` was run with the real Dart analyzer against:
Flutter stable (GitHub snapshot dated 2026-12-10, with `dart:ui` from the engine sources via `_embedder.yaml`), and the **exact version lines `pubspec.yaml` resolves to**: firebase_core 3.15.2, cloud_firestore 5.6.12, firebase_auth 5.7.0, cloud_functions 5.6.2, firebase_app_check 0.3.2+10, firebase_crashlytics 4.3.10, provider 6.1.6, url_launcher 6.3.3, path_provider 2.1.6, share_plus 10.1.4 (+cross_file 0.3.5+5), pdf 3.13.1, csv 6.0.0, flutter_test.
**Result: 0 errors, 0 warnings, 0 lints** over all `lib/` and `test/` files (including the widget and export tests).
A negative control (planted bad Firestore call, wrong widget argument, bad provider usage, missing required constructor arguments) was caught, so the clean result is meaningful.
It also found, and I fixed, one lint (`main.dart`). Earlier it exposed that the newest `firebase_app_check`/`share_plus` releases changed APIs: the app is written for the pinned lines in `pubspec.yaml`, so **do not run `flutter pub upgrade --major-versions` without re-testing**.

Caveats: `package:listen` (Flutter's new `ChangeNotifier` home) is not on GitHub, so a minimal stand-in was used; `intl` was 0.20.x instead of 0.19. Type-checking proves the code compiles against these APIs, **not** that it behaves correctly at runtime.

`firestore.rules` was also parsed with Firebase's official ANTLR grammar (`@firebase/eslint-plugin-security-rules`): 0 findings; deliberately broken copies were rejected. Access *decisions* are still unexecuted (needs the emulator).

## 2. Test inventory and what actually ran

| Suite | Count | Ran here? | Result |
|---|---|---|---|
| Dart pure-logic: splits (incl. 4×1000 random trials), debt simplifier (600 random groups up to 30 members), balances (multi-payer, deleted, invalid, edits, settlements, 300-expense rounding), UPI link, CSV guard, Money parsing | 36 | **Yes**, real Dart 3.14.3 (Firebase/intl replaced by stubs) | **36 pass**, analyzer: no issues |
| Dart syntax of all 48 files | 48 files | **Yes** (Dart parser, exit 0) | pass |
| **Full `dart analyze lib test` vs real Flutter + pinned plugins (§2a)** | all files | **Yes** | **0 issues**, negative control passes |
| CSV export expectations run on the real csv 6.0.0 (RFC-4180 quoting, injection prefixing, Unicode/₹, round-trip) | 6 checks | **Yes** | pass |
| Firestore rules file parsed with Firebase's official grammar | 1 file | **Yes** | 0 errors (semantics not executed) |
| Cloud Functions (AI parse/summary incl. prompt-injection & output sanitising, quota, invite preview/join/claim rules, rate limit, account deletion, validation triggers, validators) against an in-memory Firestore double | 27 | **Yes**, Node 22, real firebase-functions v6 | **27 pass** |
| Firestore security-rules tests (`rules-tests/`) | 13 | **No** (emulator not downloadable) | unverified (rules *syntax* verified) |
| Flutter widget tests (add-expense validation for all 4 split modes, multi-payer, zero/negative amounts) | 7 | **No** (needs the Flutter engine) | compile-checked only |
| Export tests (PDF with ₹/Devanagari, CSV injection/quoting) | 3 | **No** (needs the Flutter engine) | compile-checked only |
| Integration tests on device/emulator (real offline→online sync) | 0 | No | **not written**: needs a device and Firebase emulators |

## 3. Verification matrix

| Feature | Implementation | Automated Test | Actual Verification |
|---|---|---|---|
| Authentication (sign-up/in/out, reset, profile, deletion) | Complete | Deletion backend: Pass · UI: none | Unverified (never run against real Firebase) |
| Groups (create, join code, archive) | Complete | Join/claim backend: Pass · rules: written, not run | Partly (server logic only) |
| Guest members & claiming | Complete | Pass (backend, 8 scenarios) | Partly (server logic only) |
| Expense management (add/edit/soft-delete/restore/history) | Complete | Widget tests written, not run | Compile-verified; runtime unverified |
| Four split methods | Complete | Pass (calculator, 4,000+ random trials) · widget tests not run | **Verified** (logic); UI unverified |
| Offline synchronization | Complete (persistence on, fire-and-forget writes, pending badges, `rev` conflict rejection, error toasts) | None possible here | **Unverified**: must be tested on a phone |
| Balance calculation | Complete | Pass | **Verified** (logic) |
| Debt simplification | Complete | Pass (600 random groups) | **Verified** (logic) |
| UPI settlement | Complete (never auto-marks paid) | Link building: Pass | Unverified on a device with a UPI app |
| PDF and CSV | Complete | CSV guard: Pass · export tests not run | PDF/CSV generation unverified |
| AI features | Complete (backend key only, validated output, user must confirm, quota, offline handling) | Backend: Pass | Unverified against the real model/API |
| Firebase security | Complete | Backend: Pass · rules: written, not run | Rules unverified (emulator) |
| Android debug build | Project complete | None | **Unverified (not built)** |
| Android release build | Project + signing config complete | None | **Unverified (not built)** |

## 4. Remaining external dependencies (need you)
1. A Flutter machine to run `flutter pub get && flutter analyze && flutter test` (expected to pass: the code already type-checks against the real framework, §2a; this runs the widget tests and builds the APK).
2. Your Firebase projects, `flutterfire configure`, secrets, deployments, App Check registration, backups (docs/FIREBASE_SETUP.md).
3. Anthropic API key (and a spend limit).
4. Your signing keystore, privacy-policy URL and support email (`lib/core/app_config.dart`).
5. A real-phone test pass using the script in `docs/RELEASE_CHECKLIST.md` §7, especially offline sync and UPI.

## 5. Known limitations
- Open guest claims (no email/phone on the guest) can be made by anyone holding the invite code, by design for friend groups; they are audited. Put an email on a guest to lock it.
- Rules cannot sum maps, so a malicious client can *write* an inconsistent expense; the server trigger flags it within seconds and every client ignores it.
- No member removal, no push notifications, English/₹ only, no emoji in PDFs, iOS not configured (platform folder not generated).
- Pinned plugin lines (§2a) are what was checked; newer major versions have breaking API changes.
- Google-services/Crashlytics Gradle plugins are added by `flutterfire configure` (needs your project); not pre-filled.
