import 'package:cloud_firestore/cloud_firestore.dart';

DateTime tsToDate(dynamic v) {
  if (v is Timestamp) return v.toDate();
  return DateTime.fromMillisecondsSinceEpoch(0);
}

Map<String, int> intMap(dynamic v) {
  final out = <String, int>{};
  if (v is Map) {
    v.forEach((k, val) {
      if (val is num) out[k.toString()] = val.toInt();
    });
  }
  return out;
}

String? nullIfEmpty(String? s) {
  if (s == null) return null;
  final t = s.trim();
  return t.isEmpty ? null : t;
}
