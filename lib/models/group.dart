import 'package:cloud_firestore/cloud_firestore.dart';

import 'parse_utils.dart';

class Group {
  const Group({
    required this.id,
    required this.name,
    required this.emoji,
    required this.createdBy,
    required this.memberUids,
    required this.inviteCode,
    required this.createdAt,
    this.archived = false,
    this.pending = false,
  });

  final String id;
  final String name;
  final String emoji;
  final String createdBy;
  final List<String> memberUids;
  final String inviteCode;
  final DateTime createdAt;

  /// Archived groups are read-only (no new expenses, payments or members).
  final bool archived;
  final bool pending;

  factory Group.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? <String, dynamic>{};
    return Group(
      id: doc.id,
      name: (d['name'] as String?) ?? 'Group',
      emoji: (d['emoji'] as String?) ?? '👥',
      createdBy: (d['createdBy'] as String?) ?? '',
      memberUids: List<String>.from((d['memberUids'] as List?) ?? const []),
      inviteCode: (d['inviteCode'] as String?) ?? '',
      createdAt: tsToDate(d['createdAt']),
      archived: (d['archived'] as bool?) ?? false,
      pending: doc.metadata.hasPendingWrites,
    );
  }
}
