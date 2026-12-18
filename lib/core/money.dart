import 'package:intl/intl.dart';

/// All money in Hisab-Kitab is stored as integer paise (₹1 = 100 paise) so
/// splits always add up exactly. Never store rupees as doubles.
class Money {
  Money._();

  static final NumberFormat _two = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );
  static final NumberFormat _zero = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  /// 123450 -> "₹1,234.50", 120000 -> "₹1,200"
  static String format(int paise) {
    final neg = paise < 0;
    final abs = paise.abs();
    final s = abs % 100 == 0
        ? _zero.format(abs ~/ 100)
        : _two.format(abs / 100);
    return neg ? '-$s' : s;
  }

  /// "1234.50" – for UPI links and CSV.
  static String plain(int paise) => (paise / 100).toStringAsFixed(2);

  /// Text for an input box: 120000 -> "1200", 120050 -> "1200.50".
  static String input(int paise) =>
      paise % 100 == 0 ? '${paise ~/ 100}' : plain(paise);

  /// Parses user input like "1,200", "₹ 450.5" into paise. Returns null if invalid.
  static int? parse(String raw) {
    final s = raw
        .trim()
        .replaceAll(',', '')
        .replaceAll('₹', '')
        .replaceAll(' ', '');
    if (s.isEmpty) return null;
    final m = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(s);
    if (m == null) return null;
    final whole = int.parse(m.group(1)!);
    final frac = m.group(2) == null
        ? 0
        : int.parse(m.group(2)!.padRight(2, '0'));
    return whole * 100 + frac;
  }
}
