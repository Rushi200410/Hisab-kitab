import 'package:cloud_firestore/cloud_firestore.dart';

import 'parse_utils.dart';

enum SplitType { equal, exact, percent, shares }

extension SplitTypeX on SplitType {
  String get label {
    switch (this) {
      case SplitType.equal:
        return 'Equal';
      case SplitType.exact:
        return 'Exact';
      case SplitType.percent:
        return '%';
      case SplitType.shares:
        return 'Shares';
    }
  }

  static SplitType parse(String? s) => SplitType.values.firstWhere(
    (e) => e.name == s,
    orElse: () => SplitType.equal,
  );
}

class Expense {
  const Expense({
    required this.id,
    required this.description,
    required this.amount,
    required this.category,
    required this.date,
    required this.payers,
    required this.splitType,
    required this.splitInputs,
    required this.splits,
    required this.createdBy,
    required this.createdAt,
    required this.updatedAt,
    this.rev = 1,
    this.deleted = false,
    this.invalid = false,
    this.invalidReason,
    this.pending = false,
  });

  final String id;
  final String description;

  /// Total bill in paise.
  final int amount;
  final String category;
  final DateTime date;

  /// memberId -> paise paid (sums to [amount]); supports multiple payers.
  final Map<String, int> payers;
  final SplitType splitType;

  /// The raw inputs the user typed (shares / bp / paise), kept so edits reload exactly.
  final Map<String, int> splitInputs;

  /// memberId -> paise owed (sums to [amount]).
  final Map<String, int> splits;
  final String createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool deleted;

  /// Edit counter for optimistic concurrency: every change must write `rev + 1`,
  /// so an edit made against stale data is rejected by the server instead of
  /// silently overwriting someone else's change.
  final int rev;

  /// Set ONLY by the server-side validator when payers/splits don't add up to the
  /// total or reference a non-member. Invalid expenses are ignored in balances.
  final bool invalid;
  final String? invalidReason;
  final bool pending;

  factory Expense.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? <String, dynamic>{};
    return Expense(
      id: doc.id,
      description: (d['description'] as String?) ?? '',
      amount: (d['amount'] as num?)?.toInt() ?? 0,
      category: (d['category'] as String?) ?? 'other',
      date: tsToDate(d['date']),
      payers: intMap(d['payers']),
      splitType: SplitTypeX.parse(d['splitType'] as String?),
      splitInputs: intMap(d['splitInputs']),
      splits: intMap(d['splits']),
      createdBy: (d['createdBy'] as String?) ?? '',
      createdAt: tsToDate(d['createdAt']),
      updatedAt: tsToDate(d['updatedAt']),
      rev: (d['rev'] as num?)?.toInt() ?? 1,
      deleted: (d['deleted'] as bool?) ?? false,
      invalid: (d['invalid'] as bool?) ?? false,
      invalidReason: d['invalidReason'] as String?,
      pending: doc.metadata.hasPendingWrites,
    );
  }

  Map<String, dynamic> toMap() => {
    'description': description,
    'amount': amount,
    'category': category,
    'date': Timestamp.fromDate(date),
    'payers': payers,
    'splitType': splitType.name,
    'splitInputs': splitInputs,
    'splits': splits,
    'createdBy': createdBy,
    'createdAt': Timestamp.fromDate(createdAt),
    'updatedAt': Timestamp.fromDate(updatedAt),
    'rev': rev,
    'deleted': deleted,
  };
}
