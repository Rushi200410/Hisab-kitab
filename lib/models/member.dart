import 'package:cloud_firestore/cloud_firestore.dart';

/// A person in a group. Registered users have [uid]; guests (added by name only)
/// have uid == null until claimed. The member id never changes on claim, so no
/// historical expense needs rewriting.
class Member {
  const Member({
    required this.id,
    required this.name,
    this.uid,
    this.isGuest = false,
    this.email,
    this.phone,
    this.upiId,
    this.pending = false,
  });

  final String id;
  final String name;
  final String? uid;
  final bool isGuest;
  final String? email;
  final String? phone;
  final String? upiId;
  final bool pending;

  bool get isClaimed => uid != null;

  factory Member.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? <String, dynamic>{};
    return Member(
      id: doc.id,
      name: (d['name'] as String?) ?? 'Unknown',
      uid: d['uid'] as String?,
      isGuest: (d['isGuest'] as bool?) ?? false,
      email: d['email'] as String?,
      phone: d['phone'] as String?,
      upiId: d['upiId'] as String?,
      pending: doc.metadata.hasPendingWrites,
    );
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'uid': uid,
    'isGuest': isGuest,
    'email': email,
    'phone': phone,
    'upiId': upiId,
  };
}
