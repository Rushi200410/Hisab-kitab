# Hisab-Kitab: Windows laptop -> Pixel phone (USB debugging)

Run everything in **PowerShell**. Replace `<...>` values. Project folder used below:
`C:\Users\User\Desktop\hisab_kitab` (the folder inside the zip is called `hisab_kitab`).

---

## 0. One-time prerequisites (skip what you already have)

```powershell
winget install --id Git.Git -e
winget install --id OpenJS.NodeJS.LTS -e
winget install --id EclipseAdoptium.Temurin.17.JDK -e
winget install --id EclipseAdoptium.Temurin.21.JDK -e
winget install --id Google.AndroidStudio -e
```
Close and reopen PowerShell, then install Flutter (stable):
```powershell
git clone https://github.com/flutter/flutter.git -b stable C:\src\flutter
setx PATH "$env:PATH;C:\src\flutter\bin;$env:LOCALAPPDATA\Pub\Cache\bin"
```
Close and reopen PowerShell again, then:
```powershell
flutter --version
flutter doctor
flutter doctor --android-licenses
```
In Android Studio: **More Actions -> SDK Manager -> SDK Tools -> tick "Android SDK Command-line Tools" and "Android SDK Platform-Tools" -> Apply.** Run `flutter doctor` until Android toolchain is green.

Firebase tools:
```powershell
npm install -g firebase-tools
dart pub global activate flutterfire_cli
firebase --version
flutterfire --version
```

---

## 1. Pixel phone (one time)

1. Settings -> About phone -> tap **Build number** 7 times
2. Settings -> System -> Developer options -> turn on **USB debugging**
3. Plug in the USB cable, choose **File transfer**, tap **Allow USB debugging** on the phone

```powershell
adb devices
flutter devices
```
You should see your Pixel listed (note its device id, e.g. `69231VDKY0008M`).

---

## 2. Unzip the project

```powershell
Expand-Archive -Path "$env:USERPROFILE\Downloads\hisab_kitab_android.zip" -DestinationPath "C:\Users\User\Desktop" -Force
cd C:\Users\User\Desktop\hisab_kitab
```

---

## 3. Firebase (one time, in YOUR account)

In https://console.firebase.google.com: create a project, enable **Authentication -> Email/Password**, create a **Firestore database** in region **asia-south1**.

```powershell
cd C:\Users\User\Desktop\hisab_kitab

firebase login
flutter pub get
flutterfire configure --project=<your-firebase-project-id> --platforms=android --yes

firebase deploy --only firestore:rules,firestore:indexes --project <your-firebase-project-id>
```

Optional now, needed later for: join by invite code, AI features, delete account, server-side validation
(requires Blaze plan + your Anthropic API key):
```powershell
cd C:\Users\User\Desktop\hisab_kitab\functions
npm install
firebase functions:secrets:set ANTHROPIC_API_KEY --project <your-firebase-project-id>
cd ..
firebase deploy --only functions --project <your-firebase-project-id>
```

---

## 4. Test the code

```powershell
cd C:\Users\User\Desktop\hisab_kitab

flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Backend tests (Cloud Functions):
```powershell
cd C:\Users\User\Desktop\hisab_kitab\functions
npm install
npm test
```

Security-rules tests (needs Java installed from step 0; downloads the Firebase emulator the first time):
```powershell
cd C:\Users\User\Desktop\hisab_kitab\rules-tests
npm install
cd ..
firebase emulators:exec --only firestore --project demo-hisab_kitab "cd rules-tests && npm test"
```

---

## 5. Run on your Pixel (USB)

```powershell
cd C:\Users\User\Desktop\hisab_kitab

flutter devices
flutter run -d <your-device-id>
```
While running: `r` = hot reload, `R` = hot restart, `q` = quit.

Build an APK and install it yourself instead:
```powershell
flutter build apk --debug
adb install -r build\app\outputs\flutter-apk\app-debug.apk
```

Release APK for friends (signed with the debug key until you create a keystore, see section 7):
```powershell
flutter build apk --release --split-per-abi
adb install -r build\app\outputs\flutter-apk\app-arm64-v8a-release.apk
```

---

## 6. Logs and troubleshooting

```powershell
adb devices                       # phone must say "device" (not "unauthorized")
adb kill-server
adb start-server
adb logcat -s flutter             # app logs
flutter doctor -v
flutter clean
flutter pub get
flutter run -v -d <your-device-id>
adb uninstall com.kaizencoders.hisabkitab     # remove the app, then reinstall
```
If you see a **"Firebase is not set up yet"** screen, step 3 (`flutterfire configure`) was not completed.

---

## 7. Release signing (when you share with friends / Play Store)

```powershell
cd C:\Users\User\Desktop\hisab_kitab\android
keytool -genkey -v -keystore upload-keystore.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload
copy key.properties.example key.properties
notepad key.properties          # fill in your passwords; storeFile=../upload-keystore.jks (BACK UP the .jks and passwords)

keytool -list -v -keystore upload-keystore.jks -alias upload   # copy SHA-1 / SHA-256 into Firebase project settings
cd ..

flutter build apk --release --split-per-abi
flutter build appbundle --release
```

---

## 8. Save your work to GitHub / release a new version

```powershell
cd C:\Users\User\Desktop\hisab_kitab
git init
git add .
git commit -m "Hisab-Kitab first working build"
git remote add origin https://github.com/<your-user>/<your-repo>.git
git branch -M main
git push -u origin main

git tag v1.0.0
git push origin v1.0.0
```
Later updates:
```powershell
git add .
git commit -m "Describe your change"
git push
```
Bump `version: 1.0.0+1` in `pubspec.yaml` before each release build (the number after `+` must always increase).
`android\key.properties`, `*.jks` and `google-services.json` are git-ignored: never commit them.
