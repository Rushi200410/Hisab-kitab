import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'firebase_options.dart';

/// Single place where crashes and unhandled errors are reported.
/// Crashlytics collection is disabled in debug builds. Reports only appear
/// once Crashlytics is enabled for the project in the Firebase console.
void _reportError(Object error, StackTrace? stack) {
  debugPrint('Unhandled error: $error\n$stack');
  if (kDebugMode) return;
  try {
    FirebaseCrashlytics.instance.recordError(error, stack);
  } catch (_) {
    // Never let error reporting itself crash the app.
  }
}

Future<void> _activateAppCheck() async {
  // App Check proves requests come from your genuine app build. Safe to leave
  // un-enforced until you switch enforcement on in the Firebase console.
  try {
    await FirebaseAppCheck.instance.activate(
      androidProvider: kDebugMode
          ? AndroidProvider.debug
          : AndroidProvider.playIntegrity,
      appleProvider: kDebugMode
          ? AppleProvider.debug
          : AppleProvider.appAttestWithDeviceCheckFallback,
    );
  } catch (e) {
    debugPrint('App Check activation failed: $e');
  }
}

Future<void> main() async {
  await runZonedGuarded<Future<void>>(() async {
    WidgetsFlutterBinding.ensureInitialized();

    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      if (!kDebugMode) {
        try {
          FirebaseCrashlytics.instance.recordFlutterFatalError(details);
        } catch (_) {}
      }
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      _reportError(error, stack);
      return true;
    };

    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    } catch (e) {
      // Not configured yet (see docs/FIREBASE_SETUP.md): show a readable message, not a blank screen.
      runApp(_SetupNeededApp(error: e.toString()));
      return;
    }
    await _activateAppCheck();
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
      !kDebugMode,
    );

    // Offline-first: reads come from the local cache, writes are queued and
    // synced automatically when the network is back (trip with zero signal = fine).
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );

    runApp(const HisabKitabApp());
  }, _reportError);
}

class _SetupNeededApp extends StatelessWidget {
  const _SetupNeededApp({required this.error});
  final String error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.settings_suggest_outlined, size: 48),
                const SizedBox(height: 16),
                Text(
                  'Firebase is not set up yet',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                const Text(
                  'This build has no Firebase configuration. Run `flutterfire configure` '
                  'in the project folder, then rebuild. Full steps: docs/FIREBASE_SETUP.md',
                ),
                const SizedBox(height: 16),
                Text(error, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
