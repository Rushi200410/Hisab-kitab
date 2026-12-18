import 'package:cloud_firestore/cloud_firestore.dart';

import 'parse_utils.dart';

/// Immutable audit-trail record written alongside every expense change.
class HistoryEntry {
  const HistoryEntry({
    required this.id,
    required this.action,
    required this.byUid,
    required this.byName,
    required this.at,
    required this.summary,
  });

  final String id;
  final String action; // created | edited | deleted | restored
  final String byUid;
  final String byName;
  final DateTime at;
  final String summary;

  factory HistoryEntry.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? <String, dynamic>{};
    return HistoryEntry(
      id: doc.id,
      action: (d['action'] as String?) ?? 'edited',
      byUid: (d['byUid'] as String?) ?? '',
      byName: (d['byName'] as String?) ?? 'Someone',
      at: tsToDate(d['at']),
      summary: (d['summary'] as String?) ?? '',
    );
  }

  static Map<String, dynamic> create({
    required String action,
    required String byUid,
    required String byName,
    required String summary,
    required Map<String, dynamic> snapshot,
  }) => {
    'action': action,
    'byUid': byUid,
    'byName': byName,
    'at': Timestamp.now(),
    'summary': summary,
    'snapshot': snapshot,
  };
}
