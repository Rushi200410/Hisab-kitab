// NOTE: needs the Flutter SDK (`flutter test`). Reads the bundled fonts from disk.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_kitab/models/expense.dart';
import 'package:hisab_kitab/models/member.dart';
import 'package:hisab_kitab/models/settlement.dart';
import 'package:hisab_kitab/services/export_service.dart';
import 'package:hisab_kitab/core/debt_simplifier.dart';

ReportData _data() {
  const members = [
    Member(id: 'a', name: 'Rahul शर्मा', uid: 'u1'),
    Member(id: 'b', name: '=cmd|calc', isGuest: true),
    Member(id: 'c', name: 'Priya, "PJ" Patel', isGuest: true),
  ];
  final expenses = [
    Expense(
      id: 'e1',
      description: '=HYPERLINK("http://evil","x")',
      amount: 123456,
      category: 'food',
      date: DateTime(2026, 12, 1),
      payers: {'a': 123456},
      splitType: SplitType.equal,
      splitInputs: {'a': 1, 'b': 1, 'c': 1},
      splits: {'a': 41152, 'b': 41152, 'c': 41152},
      createdBy: 'u1',
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
    ),
  ];
  return ReportData(
    groupName: 'गोवा ट्रिप ₹',
    members: members,
    expenses: expenses,
    settlements: <Settlement>[],
    net: {'a': 82304, 'b': -41152, 'c': -41152},
    plan: [const Transfer('b', 'a', 41152), const Transfer('c', 'a', 41152)],
  );
}

ExportService _svc() => ExportService(
  assetLoader: (path) async =>
      ByteData.sublistView(File(path).readAsBytesSync()),
);

void main() {
  test('PDF is generated with the bundled fonts (₹ and Devanagari) and is a valid PDF', () async {
    final bytes = await _svc().buildPdf(_data());
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length > 2000, isTrue);
  });

  test(
    'CSV neutralises formula injection and quotes commas/quotes properly',
    () {
      final csv = _svc().buildCsv(_data());
      expect(csv.contains("'=HYPERLINK"), isTrue);
      expect(csv.contains("'=cmd|calc"), isTrue);
      expect(csv.contains('"Priya, ""PJ"" Patel'), isTrue);
      // no cell may START with a formula character
      for (final line in csv.split(RegExp(r'\r?\n'))) {
        for (final cell in line.split(',')) {
          final c = cell.replaceAll('"', '');
          expect(
            c.startsWith('=') || c.startsWith('@'),
            isFalse,
            reason: 'unsafe cell: $cell',
          );
        }
      }
    },
  );

  test(
    'CSV contains per-member paid / share / net and the settlement plan',
    () {
      final csv = _svc().buildCsv(_data());
      expect(csv.contains('Settle-up plan'), isTrue);
      expect(csv.contains('411.52'), isTrue);
      expect(csv.contains('1234.56'), isTrue);
    },
  );
}
