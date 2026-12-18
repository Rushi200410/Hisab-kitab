import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'repositories/auth_repository.dart';
import 'repositories/group_repository.dart';
import 'repositories/user_repository.dart';
import 'services/account_service.dart';
import 'services/ai_service.dart';
import 'services/export_service.dart';
import 'services/invite_service.dart';
import 'services/write_errors.dart';
import 'state/session_controller.dart';
import 'ui/screens/auth_screen.dart';
import 'ui/screens/home_screen.dart';
import 'ui/theme.dart';

class HisabKitabApp extends StatefulWidget {
  const HisabKitabApp({super.key});

  @override
  State<HisabKitabApp> createState() => _HisabKitabAppState();
}

class _HisabKitabAppState extends State<HisabKitabApp> {
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<String>? _errorSub;

  @override
  void initState() {
    super.initState();
    // Show failed background writes (e.g. rejected after coming back online).
    _errorSub = WriteErrors.stream.listen((msg) {
      final m = _messengerKey.currentState;
      if (m == null) return;
      m.hideCurrentSnackBar();
      m.showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 6)),
      );
    });
  }

  @override
  void dispose() {
    _errorSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AuthRepository>(create: (_) => AuthRepository()),
        Provider<UserRepository>(create: (_) => UserRepository()),
        Provider<GroupRepository>(create: (_) => GroupRepository()),
        Provider<AiService>(create: (_) => AiService()),
        Provider<InviteService>(create: (_) => InviteService()),
        Provider<AccountService>(create: (_) => AccountService()),
        Provider<ExportService>(create: (_) => ExportService()),
        ChangeNotifierProvider<SessionController>(
          create: (ctx) => SessionController(
            ctx.read<AuthRepository>(),
            ctx.read<UserRepository>(),
          ),
        ),
      ],
      child: MaterialApp(
        title: 'Hisab-Kitab',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: _messengerKey,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: ThemeMode.system,
        home: const _Gate(),
      ),
    );
  }
}

class _Gate extends StatelessWidget {
  const _Gate();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SessionController>();
    if (!s.ready) return const _Splash();
    if (s.firebaseUser == null) return const AuthScreen();
    if (s.me == null) return const _Splash();
    return const HomeScreen();
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}
