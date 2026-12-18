import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../repositories/auth_repository.dart';
import '../repositories/user_repository.dart';

/// Tracks the signed-in Firebase user and their profile document.
class SessionController extends ChangeNotifier {
  SessionController(this._auth, this._users) {
    _authSub = _auth.authState.listen(_onAuth);
  }

  final AuthRepository _auth;
  final UserRepository _users;
  StreamSubscription<User?>? _authSub;
  StreamSubscription<AppUser?>? _profileSub;

  User? firebaseUser;
  AppUser? me;
  bool ready = false;

  Future<void> _onAuth(User? u) async {
    await _profileSub?.cancel();
    _profileSub = null;
    firebaseUser = u;
    me = null;
    if (u == null) {
      ready = true;
      notifyListeners();
      return;
    }
    await _users.ensureProfile(u, preferredName: _auth.consumePendingName());
    _profileSub = _users
        .watchProfile(u.uid)
        .listen(
          (p) {
            me = p;
            ready = true;
            notifyListeners();
          },
          onError: (Object e) {
            debugPrint('profile stream error: $e');
            ready = true;
            notifyListeners();
          },
        );
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _profileSub?.cancel();
    super.dispose();
  }
}
