import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_kitab/core/money.dart';
import 'package:hisab_kitab/core/split_calculator.dart';
import 'package:hisab_kitab/models/expense.dart';

int _sum(Map<String, int> m) => m.values.fold(0, (a, b) => a + b);

void main() {
  group('Money.parse', () {
    test('parses rupees and paise', () {
      expect(Money.parse('1200'), 120000);
      expect(Money.parse('1,200.5'), 120050);
      expect(Money.parse('₹ 99.99'), 9999);
      expect(Money.parse('abc'), isNull);
      expect(Money.parse('1.234'), isNull);
      expect(Money.parse(''), isNull);
    });
  });

  group('SplitCalculator', () {
    test('equal split of 100 among 3 keeps every paisa', () {
      final r = SplitCalculator.calculate(
        total: 10000,
        type: SplitType.equal,
        inputs: {'a': 1, 'b': 1, 'c': 1},
      );
      expect(r.isValid, isTrue);
      expect(_sum(r.amounts), 10000);
      expect(r.amounts.values.toSet(), {3334, 3333});
      // deterministic: the extra paisa goes to the smallest id
      expect(r.amounts['a'], 3334);
    });

    test('exact must match total', () {
      final bad = SplitCalculator.calculate(
        total: 10000,
        type: SplitType.exact,
        inputs: {'a': 4000, 'b': 5000},
      );
      expect(bad.isValid, isFalse);
      final good = SplitCalculator.calculate(
        total: 10000,
        type: SplitType.exact,
        inputs: {'a': 4000, 'b': 6000},
      );
      expect(good.isValid, isTrue);
      expect(good.amounts, {'a': 4000, 'b': 6000});
    });

    test('percent must total 100% and always sums to the bill', () {
      final bad = SplitCalculator.calculate(
        total: 9999,
        type: SplitType.percent,
        inputs: {'a': 5000, 'b': 4000},
      );
      expect(bad.isValid, isFalse);
      final good = SplitCalculator.calculate(
        total: 9999,
        type: SplitType.percent,
        inputs: {'a': 3333, 'b': 3333, 'c': 3334},
      );
      expect(good.isValid, isTrue);
      expect(_sum(good.amounts), 9999);
    });

    test('shares are proportional and sum exactly', () {
      final r = SplitCalculator.calculate(
        total: 100000,
        type: SplitType.shares,
        inputs: {'a': 1, 'b': 2, 'c': 4},
      );
      expect(r.isValid, isTrue);
      expect(_sum(r.amounts), 100000);
      expect(r.amounts['c']! > r.amounts['b']!, isTrue);
      expect(r.amounts['b']! > r.amounts['a']!, isTrue);
    });

    test('rejects empty selection and zero total', () {
      expect(
        SplitCalculator.calculate(
          total: 0,
          type: SplitType.equal,
          inputs: {'a': 1},
        ).isValid,
        isFalse,
      );
      expect(
        SplitCalculator.calculate(
          total: 100,
          type: SplitType.equal,
          inputs: {},
        ).isValid,
        isFalse,
      );
    });
  });
}
