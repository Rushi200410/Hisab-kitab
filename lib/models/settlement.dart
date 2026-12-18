import 'package:cloud_firestore/cloud_firestore.dart';

import 'parse_utils.dart';

/// A payment between two members ("fromId paid toId").
class Settlement {
  const Settlement({
    required this.id,
    required this.fromId,
    required this.toId,
    required this.amount,
    required this.method,
    required this.date,
    required this.createdBy,
    required this.createdAt,
    this.note,
    this.deleted = false,
    this.invalid = false,
    this.pending = false,
  });

  final String id;
  final String fromId;
  final String toId;
  final int amount; // paise
  final String method; // 'cash' | 'upi'
  final DateTime date;
  final String createdBy;
  final DateTime createdAt;
  final String? note;
  final bool deleted;

  /// Set only by the server-side validator (e.g. a payment to a non-member).
  final bool invalid;
  final bool pending;

  factory Settlement.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? <String, dynamic>{};
    return Settlement(
      id: doc.id,
      fromId: (d['fromId'] as String?) ?? '',
      toId: (d['toId'] as String?) ?? '',
      amount: (d['amount'] as num?)?.toInt() ?? 0,
      method: (d['method'] as String?) ?? 'cash',
      date: tsToDate(d['date']),
      createdBy: (d['createdBy'] as String?) ?? '',
      createdAt: tsToDate(d['createdAt']),
      note: d['note'] as String?,
      deleted: (d['deleted'] as bool?) ?? false,
      invalid: (d['invalid'] as bool?) ?? false,
      pending: doc.metadata.hasPendingWrites,
    );
  }

  Map<String, dynamic> toMap() => {
    'fromId': fromId,
    'toId': toId,
    'amount': amount,
    'method': method,
    'date': Timestamp.fromDate(date),
    'createdBy': createdBy,
    'createdAt': Timestamp.fromDate(createdAt),
    'note': note,
    'deleted': deleted,
  };
}
