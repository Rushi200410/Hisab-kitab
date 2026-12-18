import 'dart:io';

import 'package:csv/csv.dart';
import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../core/balance_engine.dart';
import '../core/categories.dart';
import '../core/csv_safety.dart';
import '../core/debt_simplifier.dart';
import '../core/money.dart';
import '../models/expense.dart';
import '../models/member.dart';
import '../models/settlement.dart';

/// Everything an export / AI digest needs, with real member names (no "You").
class ReportData {
  ReportData({
    required this.groupName,
    required this.members,
    required this.expenses,
    required this.settlements,
    required this.net,
    required this.plan,
  });

  final String groupName;
  final List<Member> members;
  final List<Expense> expenses; // non-deleted
  final List<Settlement> settlements; // non-deleted
  final Map<String, int> net;
  final List<Transfer> plan;

  String name(String id) {
    for (final m in members) {
      if (m.id == id) return m.name;
    }
    return 'Unknown';
  }

  int get total => expenses.fold<int>(0, (a, e) => a + e.amount);

  DateTime? get firstDate => expenses.isEmpty
      ? null
      : expenses.map((e) => e.date).reduce((a, b) => a.isBefore(b) ? a : b);
  DateTime? get lastDate => expenses.isEmpty
      ? null
      : expenses.map((e) => e.date).reduce((a, b) => a.isAfter(b) ? a : b);

  String get dateRange {
    final f = DateFormat('d MMM yyyy');
    final a = firstDate;
    final b = lastDate;
    if (a == null || b == null) return 'No expenses yet';
    return a == b || f.format(a) == f.format(b)
        ? f.format(a)
        : '${f.format(a)} – ${f.format(b)}';
  }

  /// Compact, privacy-light digest sent to the AI summary function.
  Map<String, dynamic> toDigest() {
    final paid = BalanceEngine.paidTotals(expenses);
    final owed = BalanceEngine.owedTotals(expenses);
    final cats = BalanceEngine.categoryTotals(expenses);
    final sorted = [...expenses]..sort((a, b) => a.date.compareTo(b.date));
    final capped = sorted.length > 150
        ? sorted.sublist(sorted.length - 150)
        : sorted;
    return {
      'groupName': groupName,
      'currency': 'INR',
      'dateRange': dateRange,
      'memberCount': members.length,
      'totalRupees': total / 100,
      'expenseCount': expenses.length,
      'members': [
        for (final m in members)
          {
            'name': m.name,
            'paidRupees': (paid[m.id] ?? 0) / 100,
            'shareRupees': (owed[m.id] ?? 0) / 100,
            'netRupees': (net[m.id] ?? 0) / 100,
          },
      ],
      'categoriesRupees': {for (final e in cats.entries) e.key: e.value / 100},
      'expenses': [
        for (final e in capped)
          {
            'date': DateFormat('yyyy-MM-dd').format(e.date),
            'description': e.description,
            'category': e.category,
            'rupees': e.amount / 100,
            'paidBy': e.payers.keys.map(name).toList(),
          },
      ],
      'settlementPlan': [
        for (final t in plan)
          {'from': name(t.from), 'to': name(t.to), 'rupees': t.amount / 100},
      ],
    };
  }
}

class ExportService {
  /// [assetLoader] is injectable so tests can read the fonts from disk.
  ExportService({Future<ByteData> Function(String path)? assetLoader})
    : _load = assetLoader ?? rootBundle.load;

  final Future<ByteData> Function(String path) _load;

  static final DateFormat _day = DateFormat('d MMM yyyy');

  // ------------------------------------------------------------------ CSV

  String buildCsv(ReportData d) {
    final rows = <List<dynamic>>[];
    rows.add([
      'Date',
      'Description',
      'Category',
      'Total (INR)',
      'Paid by',
      'Split',
      ...d.members.map((m) => csvSafe('${m.name} share')),
    ]);
    final sorted = [...d.expenses]..sort((a, b) => a.date.compareTo(b.date));
    for (final e in sorted) {
      rows.add([
        DateFormat('yyyy-MM-dd').format(e.date),
        csvSafe(e.description),
        Categories.byId(e.category).label,
        Money.plain(e.amount),
        csvSafe(
          e.payers.entries
              .map((p) => '${d.name(p.key)} (${Money.plain(p.value)})')
              .join(', '),
        ),
        e.splitType.label,
        ...d.members.map((m) => Money.plain(e.splits[m.id] ?? 0)),
      ]);
    }
    rows.add([]);
    rows.add(['Member', 'Paid (INR)', 'Share (INR)', 'Net (INR)']);
    final paid = BalanceEngine.paidTotals(d.expenses);
    final owed = BalanceEngine.owedTotals(d.expenses);
    for (final m in d.members) {
      rows.add([
        csvSafe(m.name),
        Money.plain(paid[m.id] ?? 0),
        Money.plain(owed[m.id] ?? 0),
        Money.plain(d.net[m.id] ?? 0),
      ]);
    }
    rows.add([]);
    rows.add(['Settle-up plan']);
    for (final t in d.plan) {
      rows.add([
        csvSafe('${d.name(t.from)} pays ${d.name(t.to)}'),
        Money.plain(t.amount),
      ]);
    }
    return const ListToCsvConverter().convert(rows);
  }

  // ------------------------------------------------------------------ PDF

  Future<List<int>> buildPdf(ReportData d) async {
    // Bundled Noto fonts: Latin + the ₹ sign, with a Devanagari fallback so
    // Hindi/Marathi names render. (Emoji are not covered by these fonts.)
    final regular = pw.Font.ttf(
      await _load('assets/fonts/NotoSans-Regular.ttf'),
    );
    final bold = pw.Font.ttf(await _load('assets/fonts/NotoSans-Bold.ttf'));
    final devRegular = pw.Font.ttf(
      await _load('assets/fonts/NotoSansDevanagari-Regular.ttf'),
    );
    final devBold = pw.Font.ttf(
      await _load('assets/fonts/NotoSansDevanagari-Bold.ttf'),
    );
    final theme = pw.ThemeData.withFont(
      base: regular,
      bold: bold,
      fontFallback: [devRegular, devBold],
    );

    final doc = pw.Document(title: '${d.groupName} – expense report');
    final paid = BalanceEngine.paidTotals(d.expenses);
    final owed = BalanceEngine.owedTotals(d.expenses);
    final cats = BalanceEngine.categoryTotals(d.expenses).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final sorted = [...d.expenses]..sort((a, b) => a.date.compareTo(b.date));

    final h1 = pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold);
    final h2 = pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold);
    const small = pw.TextStyle(fontSize: 9);
    final headerStyle = pw.TextStyle(
      fontSize: 9,
      fontWeight: pw.FontWeight.bold,
    );

    doc.addPage(
      pw.MultiPage(
        theme: theme,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (ctx) => [
          pw.Text(d.groupName, style: h1),
          pw.SizedBox(height: 2),
          pw.Text(d.dateRange, style: small),
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey200,
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Total spent: ${Money.format(d.total)}', style: h2),
                pw.Text('${d.expenses.length} expenses', style: small),
                pw.Text(
                  'Avg per person: ${Money.format(d.members.isEmpty ? 0 : d.total ~/ d.members.length)}',
                  style: small,
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Text('Who paid and who owes', style: h2),
          pw.SizedBox(height: 4),
          pw.TableHelper.fromTextArray(
            headers: ['Member', 'Paid', 'Share', 'Net'],
            data: [
              for (final m in d.members)
                [
                  m.name,
                  Money.format(paid[m.id] ?? 0),
                  Money.format(owed[m.id] ?? 0),
                  (d.net[m.id] ?? 0) >= 0
                      ? '+${Money.format(d.net[m.id] ?? 0)}'
                      : Money.format(d.net[m.id] ?? 0),
                ],
            ],
            headerStyle: headerStyle,
            cellStyle: small,
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            cellAlignments: {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerRight,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
            },
          ),
          pw.SizedBox(height: 10),
          pw.Text('Settle up', style: h2),
          pw.SizedBox(height: 4),
          if (d.plan.isEmpty)
            pw.Text('Everyone is settled up.', style: small)
          else
            for (final t in d.plan)
              pw.Text(
                '${d.name(t.from)} pays ${d.name(t.to)}  ${Money.format(t.amount)}',
                style: small,
              ),
          if (cats.isNotEmpty) ...[
            pw.SizedBox(height: 10),
            pw.Text('By category', style: h2),
            pw.SizedBox(height: 4),
            pw.Text(
              cats
                  .map(
                    (e) =>
                        '${Categories.byId(e.key).label} ${Money.format(e.value)}',
                  )
                  .join('   •   '),
              style: small,
            ),
          ],
          pw.SizedBox(height: 10),
          pw.Text('All expenses', style: h2),
          pw.SizedBox(height: 4),
          pw.TableHelper.fromTextArray(
            headers: ['Date', 'Description', 'Category', 'Paid by', 'Amount'],
            data: [
              for (final e in sorted)
                [
                  _day.format(e.date),
                  e.description,
                  Categories.byId(e.category).label,
                  e.payers.keys.map(d.name).join(', '),
                  Money.format(e.amount),
                ],
            ],
            headerStyle: headerStyle,
            cellStyle: small,
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            cellAlignments: {4: pw.Alignment.centerRight},
          ),
          pw.SizedBox(height: 10),
          pw.Text(
            'Generated by Hisab-Kitab',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ],
      ),
    );
    return doc.save();
  }

  // ------------------------------------------------------------------ share

  static String _fileSafe(String s) =>
      s.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim().replaceAll(' ', '_');

  Future<void> sharePdf(ReportData d) async {
    final bytes = await buildPdf(d);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${_fileSafe(d.groupName)}_expenses.pdf');
    await file.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'application/pdf')],
      subject: '${d.groupName} – expense report',
      text:
          '${d.groupName}: ${Money.format(d.total)} across ${d.expenses.length} expenses.',
    );
  }

  Future<void> shareCsv(ReportData d) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${_fileSafe(d.groupName)}_expenses.csv');
    await file.writeAsString(buildCsv(d), flush: true);
    await Share.shareXFiles([
      XFile(file.path, mimeType: 'text/csv'),
    ], subject: '${d.groupName} – expenses (CSV)');
  }
}
