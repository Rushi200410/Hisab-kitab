# Install Hisab-Kitab on your Android phone: quick start

## What you need (one time)
- A computer with **Flutter** (`flutter doctor` all green for Android), **Node.js 22**, `firebase-tools`, `flutterfire_cli`
- A **Firebase project** (create it at console.firebase.google.com). In it: enable **Authentication → Email/Password** and create a **Firestore database** in region **asia-south1**
- A phone with **USB debugging** on (Settings → Developer options), connected by cable

## One command
```bash
bash scripts/first_run.sh <your-firebase-project-id>
```
It configures Firebase, deploys the security rules, runs `flutter analyze` + `flutter test`, builds the debug APK and installs it.
If a step fails, **stop and send me the exact error text**: the app already type-checks against the real framework, so any failure is most likely environment setup, and I can fix it quickly.

## What works with and without Cloud Functions
| Works right after the command above | Needs `--with-functions` (Blaze plan + Anthropic key) |
|---|---|
| Sign-up/in, groups, guests, all 4 split modes, multi-payer, balances, settle-up plan, UPI pay + record payment, offline mode, PDF/CSV export, archive | Join by invite code, AI trip summary, AI smart entry, delete account, server-side validation flags |

For your **first test, use one phone** (or two phones signed in as different users once you deploy functions for join-by-code).

## First 10-minute test (do in this order)
1. Sign up → create a group → add two guest friends.
2. Add an expense of each type (Equal, Exact, %, Shares). Try an invalid split: Save must stay disabled.
3. Check **Summary**: banner, settle-up plan, balances match your mental math.
4. **Airplane mode ON** → add 2 expenses, edit one, delete one → cloud badges show → airplane mode OFF → badges disappear.
5. Settle Up → **Pay via UPI** with a real UPI app installed → come back → **Record payment** → plan updates.
6. Menu → **Share PDF** and **Share CSV**: open in WhatsApp/Sheets; names and ₹ look right.
7. Archive the group: add-expense button disappears.
8. (After functions) second phone: **Join with code**, claim a guest, AI summary, AI smart entry.

## If something looks wrong
Collect: the screen + what you tapped, and the log from `adb logcat -s flutter` (or the terminal during `flutter run`). Send them to me.

## Sharing with friends later
`flutter build apk --release --split-per-abi`, then follow `docs/ANDROID_BUILD.md` (signing) and `docs/RELEASE_CHECKLIST.md`.
