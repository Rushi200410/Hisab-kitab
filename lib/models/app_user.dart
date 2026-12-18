import 'package:cloud_firestore/cloud_firestore.dart';

class AppUser {
  const AppUser({
    required this.uid,
    required this.name,
    required this.email,
    this.phone,
    this.upiId,
  });

  final String uid;
  final String name;
  final String email;
  final String? phone;
  final String? upiId;

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? <String, dynamic>{};
    return AppUser(
      uid: doc.id,
      name: (d['name'] as String?) ?? 'Me',
      email: (d['email'] as String?) ?? '',
      phone: d['phone'] as String?,
      upiId: d['upiId'] as String?,
    );
  }
}
