import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../models/parse_utils.dart';
import '../services/write_errors.dart';

class UserRepository {
  UserRepository([FirebaseFirestore? fs])
    : _db = fs ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection('users');

  Stream<AppUser?> watchProfile(String uid) => _users
      .doc(uid)
      .snapshots()
      .map((d) => d.exists ? AppUser.fromDoc(d) : null);

  /// Creates users/{uid} on first sign-in (never overwrites an existing profile).
  Future<void> ensureProfile(User user, {String? preferredName}) async {
    final ref = _users.doc(user.uid);
    try {
      final snap = await ref.get();
      if (snap.exists) return;
    } catch (_) {
      // Offline with nothing cached: fall through and queue the create.
    }
    final name =
        nullIfEmpty(preferredName) ??
        nullIfEmpty(user.displayName) ??
        (user.email?.split('@').first ?? 'Me');
    fireWrite(
      ref.set({
        'name': name,
        'email': user.email ?? '',
        'createdAt': Timestamp.now(),
      }, SetOptions(merge: true)),
      'profile',
    );
  }

  /// Saves the profile and mirrors name/phone/UPI onto this user's member
  /// record in every group (so friends can pay them with one tap).
  Future<void> updateProfile({
    required String uid,
    required String name,
    String? phone,
    String? upiId,
  }) async {
    final batch = _db.batch();
    batch.set(_users.doc(uid), {
      'name': name.trim(),
      'phone': nullIfEmpty(phone),
      'upiId': nullIfEmpty(upiId),
    }, SetOptions(merge: true));
    try {
      final groups = await _db
          .collection('groups')
          .where('memberUids', arrayContains: uid)
          .get();
      for (final g in groups.docs) {
        final mine = await g.reference
            .collection('members')
            .where('uid', isEqualTo: uid)
            .get();
        for (final m in mine.docs) {
          batch.update(m.reference, {
            'name': name.trim(),
            'phone': nullIfEmpty(phone),
            'upiId': nullIfEmpty(upiId),
          });
        }
      }
    } catch (e) {
      debugPrint('Could not mirror profile to groups: $e');
    }
    fireWrite(batch.commit(), 'profile');
  }
}
