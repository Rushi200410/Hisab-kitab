#!/usr/bin/env python3
"""
Run AFTER `flutter create .` — adds the platform bits Hisab-Kitab needs so the
one-tap UPI payment works:

  Android: <queries> entry so the app may see/launch UPI apps (Android 11+)
  iOS    : LSApplicationQueriesSchemes for upi / popular UPI apps

Safe to run more than once.
"""
import pathlib
import sys

root = pathlib.Path(__file__).resolve().parent.parent

# ---------------------------------------------------------------- Android
manifest = root / "android/app/src/main/AndroidManifest.xml"
if manifest.exists():
    text = manifest.read_text()
    if 'android:scheme="upi"' in text:
        print("Android manifest already patched.")
    else:
        queries = (
            "    <queries>\n"
            "        <intent>\n"
            '            <action android:name="android.intent.action.VIEW" />\n'
            '            <data android:scheme="upi" />\n'
            "        </intent>\n"
            "    </queries>\n"
        )
        if "<queries>" in text:
            text = text.replace(
                "<queries>",
                "<queries>\n        <intent>\n"
                '            <action android:name="android.intent.action.VIEW" />\n'
                '            <data android:scheme="upi" />\n'
                "        </intent>",
                1,
            )
        else:
            text = text.replace("<application", queries + "    <application", 1)
        # Internet permission is only auto-added in debug builds.
        if "android.permission.INTERNET" not in text:
            text = text.replace(
                "<application",
                '<uses-permission android:name="android.permission.INTERNET" />\n    <application',
                1,
            )
        manifest.write_text(text)
        print("Patched", manifest)
else:
    print("android/ not found - run `flutter create .` first", file=sys.stderr)

# ---------------------------------------------------------------- iOS
plist = root / "ios/Runner/Info.plist"
if plist.exists():
    text = plist.read_text()
    if "LSApplicationQueriesSchemes" in text:
        print("Info.plist already has LSApplicationQueriesSchemes - check it includes 'upi'.")
    else:
        block = (
            "\t<key>LSApplicationQueriesSchemes</key>\n"
            "\t<array>\n"
            "\t\t<string>upi</string>\n"
            "\t\t<string>gpay</string>\n"
            "\t\t<string>tez</string>\n"
            "\t\t<string>phonepe</string>\n"
            "\t\t<string>paytmmp</string>\n"
            "\t\t<string>credpay</string>\n"
            "\t</array>\n"
        )
        idx = text.rfind("</dict>")
        text = text[:idx] + block + text[idx:]
        plist.write_text(text)
        print("Patched", plist)
else:
    print("ios/ not found - run `flutter create .` first", file=sys.stderr)
