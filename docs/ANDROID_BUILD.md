# Building Hisab-Kitab for Android

The `android/` folder is complete (generated from Flutter's current stable template: Gradle 9.5.0, AGP 9.3.1, Kotlin 2.4.20, compile/target SDK 36, min SDK = Flutter default). `gradlew` and the wrapper jar are created automatically by Flutter on the first build.

Application id: **`com.kaizencoders.hisabkitab`** (change it in `android/app/build.gradle.kts` + `MainActivity.kt` folder/package *before* your first Firebase registration; changing it later means a different app).

## Prerequisites
Flutter (stable), Android Studio or the Android SDK command-line tools, JDK 17+. Run `flutter doctor` and fix anything red.

## Debug APK (for testing on your phone)
```bash
flutter pub get
flutterfire configure --project=<dev-project-id> --platforms=android   # see docs/FIREBASE_SETUP.md
flutter build apk --debug
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```
(Or `flutter run` with the phone connected and USB debugging on.) Without `flutterfire configure` the app opens and shows a "Firebase is not set up yet" screen instead of crashing.

## Release signing (one time)
Create your own upload key. **Back up the .jks file and both passwords; if you lose them you cannot update the app on Google Play.**
```bash
keytool -genkey -v -keystore ~/upload-keystore.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload
cp ~/upload-keystore.jks android/upload-keystore.jks
cp android/key.properties.example android/key.properties    # then fill in your passwords
```
`key.properties` and `*.jks` are git-ignored. Get the fingerprints for Firebase/App Check:
```bash
keytool -list -v -keystore android/upload-keystore.jks -alias upload | grep -E "SHA1|SHA256"
```
Add them under Firebase → Project settings → your Android app → *SHA certificate fingerprints*, then re-download `google-services.json` (or re-run `flutterfire configure`). If you publish through Google Play with *Play App Signing*, also add the **app signing key** SHA-256 shown in Play Console.

## Release builds
```bash
flutter build apk --release --split-per-abi      # APKs to send to friends: build/app/outputs/flutter-apk/
flutter build appbundle --release                # Play Store: build/app/outputs/bundle/release/app-release.aab
```
If `key.properties` is missing the build still succeeds but is signed with the debug key (a warning is printed): fine for installing on your own phone, **not** uploadable to Play.

## Version bumps
Edit `version: 1.0.0+1` in `pubspec.yaml` (`name+buildNumber`). The build number must increase for every Play upload.

## Installing on friends' phones
Send the `app-arm64-v8a-release.apk` (works on virtually all current phones). They must allow "install unknown apps" for the app they open it with. For anything beyond a few friends, use Play **internal testing** (up to 100 testers, no review wait).
