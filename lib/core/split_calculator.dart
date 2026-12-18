import '../models/expense.dart';
import 'money.dart';

class SplitResult {
  const SplitResult(this.amounts, [this.error]);

  /// memberId -> owed amount in paise (sums to the total when [isValid]).
  final Map<String, int> amounts;
  final String? error;
  bool get isValid => error == null;
}

/// Turns the user's split inputs into exact per-member amounts that always
/// sum to the bill (largest-remainder rounding, no lost paise).
///
/// [inputs] contains ONLY the selected participants:
///  - equal   : value ignored (use 1)
///  - exact   : paise
///  - percent : basis points (50.25% = 5025); must total 10000
///  - shares  : share counts (> 0)
class SplitCalculator {
  SplitCalculator._();

  static SplitResult calculate({
    required int total,
    required SplitType type,
    required Map<String, int> inputs,
  }) {
    if (total <= 0) return const SplitResult({}, 'Enter an amount');
    if (inputs.isEmpty)
      return const SplitResult({}, 'Select at least one person');
    if (inputs.values.any((v) => v < 0)) {
      return const SplitResult({}, 'Values cannot be negative');
    }

    switch (type) {
      case SplitType.equal:
        return SplitResult(
          _proportional(total, {for (final id in inputs.keys) id: 1}),
        );

      case SplitType.shares:
        final w = <String, int>{
          for (final e in inputs.entries)
            if (e.value > 0) e.key: e.value,
        };
        if (w.isEmpty)
          return const SplitResult({}, 'Give at least one person a share');
        return SplitResult(_proportional(total, w));

      case SplitType.percent:
        final sum = inputs.values.fold<int>(0, (a, b) => a + b);
        if (sum != 10000) {
          final pct = (sum / 100).toStringAsFixed(sum % 100 == 0 ? 0 : 2);
          return SplitResult({}, 'Percentages add up to $pct%, need 100%');
        }
        final w = <String, int>{
          for (final e in inputs.entries)
            if (e.value > 0) e.key: e.value,
        };
        return SplitResult(_proportional(total, w));

      case SplitType.exact:
        final sum = inputs.values.fold<int>(0, (a, b) => a + b);
        final amounts = <String, int>{
          for (final e in inputs.entries)
            if (e.value > 0) e.key: e.value,
        };
        if (sum != total) {
          final diff = total - sum;
          final msg = diff > 0
              ? '${Money.format(diff)} still to assign'
              : '${Money.format(-diff)} over the total';
          return SplitResult(
            amounts,
            '${Money.format(sum)} of ${Money.format(total)} assigned — $msg',
          );
        }
        return SplitResult(amounts);
    }
  }

  /// Largest-remainder method. Deterministic: ties go to the smaller id.
  static Map<String, int> _proportional(int total, Map<String, int> weights) {
    final sumW = weights.values.fold<int>(0, (a, b) => a + b);
    final result = <String, int>{};
    final remainders = <MapEntry<String, int>>[];
    var assigned = 0;
    weights.forEach((id, w) {
      final prod = total * w;
      final base = prod ~/ sumW;
      result[id] = base;
      assigned += base;
      remainders.add(MapEntry(id, prod % sumW));
    });
    var left = total - assigned;
    remainders.sort((a, b) {
      final c = b.value.compareTo(a.value);
      return c != 0 ? c : a.key.compareTo(b.key);
    });
    var i = 0;
    while (left > 0) {
      final id = remainders[i % remainders.length].key;
      result[id] = result[id]! + 1;
      left--;
      i++;
    }
    return result;
  }
}
