import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_kitab/core/split_calculator.dart';
import 'package:hisab_kitab/models/expense.dart';

int _sum(Map<String, int> m) => m.values.fold(0, (a, b) => a + b);

void main() {
  group('SplitCalculator (property tests)', () {
    test(
      'equal: always sums to the bill, shares differ by at most 1 paisa',
      () {
        final r = Random(1);
        for (var i = 0; i < 1000; i++) {
          final total = 1 + r.nextInt(50000000);
          final n = 1 + r.nextInt(15);
          final res = SplitCalculator.calculate(
            total: total,
            type: SplitType.equal,
            inputs: {for (var k = 0; k < n; k++) 'm$k': 1},
          );
          expect(res.isValid, isTrue);
          expect(_sum(res.amounts), total);
          final vals = res.amounts.values;
          expect(vals.reduce(max) - vals.reduce(min) <= 1, isTrue);
        }
      },
    );

    test('shares: sums to the bill; each amount is floor or ceil of its exact share', () {
      final r = Random(2);
      for (var i = 0; i < 1000; i++) {
        final total = 1 + r.nextInt(10000000);
        final n = 1 + r.nextInt(10);
        final w = {for (var k = 0; k < n; k++) 'm$k': 1 + r.nextInt(9)};
        final sumW = w.values.fold(0, (a, b) => a + b);
        final res = SplitCalculator.calculate(
          total: total,
          type: SplitType.shares,
          inputs: w,
        );
        expect(res.isValid, isTrue);
        expect(_sum(res.amounts), total);
        w.forEach((id, wt) {
          final floor = total * wt ~/ sumW;
          final got = res.amounts[id]!;
          expect(got == floor || got == floor + 1, isTrue);
        });
      }
    });

    test('percent: any partition of 100% sums to the bill; anything else is rejected', () {
      final r = Random(3);
      for (var i = 0; i < 1000; i++) {
        final total = 1 + r.nextInt(10000000);
        final n = 1 + r.nextInt(8);
        // random partition of 10000 basis points into n parts
        final cuts = List.generate(n - 1, (_) => r.nextInt(10001))..sort();
        final parts = <int>[];
        var prev = 0;
        for (final c in [...cuts, 10000]) {
          parts.add(c - prev);
          prev = c;
        }
        final inputs = {for (var k = 0; k < n; k++) 'm$k': parts[k]};
        final ok = SplitCalculator.calculate(
          total: total,
          type: SplitType.percent,
          inputs: inputs,
        );
        expect(ok.isValid, isTrue);
        expect(_sum(ok.amounts), total);

        final bad = Map<String, int>.of(inputs)..['m0'] = inputs['m0']! + 1;
        expect(
          SplitCalculator.calculate(
            total: total,
            type: SplitType.percent,
            inputs: bad,
          ).isValid,
          isFalse,
        );
      }
    });

    test('exact: valid only when the amounts match the bill to the paisa', () {
      expect(
        SplitCalculator.calculate(
          total: 10000,
          type: SplitType.exact,
          inputs: {'a': 4999, 'b': 5001},
        ).isValid,
        isTrue,
      );
      expect(
        SplitCalculator.calculate(
          total: 10000,
          type: SplitType.exact,
          inputs: {'a': 4999, 'b': 5000},
        ).isValid,
        isFalse,
      );
      expect(
        SplitCalculator.calculate(
          total: 10000,
          type: SplitType.exact,
          inputs: {'a': 5000, 'b': 5001},
        ).isValid,
        isFalse,
      );
      // negative values never produce a valid split, even if the sum happens to match
      expect(
        SplitCalculator.calculate(
          total: 10000,
          type: SplitType.exact,
          inputs: {'a': -100, 'b': 10100},
        ).isValid,
        isFalse,
      );
      expect(
        SplitCalculator.calculate(
          total: 10000,
          type: SplitType.percent,
          inputs: {'a': -1000, 'b': 11000},
        ).isValid,
        isFalse,
      );
      expect(
        SplitCalculator.calculate(
          total: 10000,
          type: SplitType.shares,
          inputs: {'a': -1, 'b': 2},
        ).isValid,
        isFalse,
      );
    });

    test(
      'zero / negative totals and empty selections are rejected for every type',
      () {
        for (final t in SplitType.values) {
          expect(
            SplitCalculator.calculate(
              total: 0,
              type: t,
              inputs: {'a': 1},
            ).isValid,
            isFalse,
          );
          expect(
            SplitCalculator.calculate(
              total: -5,
              type: t,
              inputs: {'a': 1},
            ).isValid,
            isFalse,
          );
          expect(
            SplitCalculator.calculate(total: 100, type: t, inputs: {}).isValid,
            isFalse,
          );
        }
        expect(
          SplitCalculator.calculate(
            total: 100,
            type: SplitType.shares,
            inputs: {'a': 0, 'b': 0},
          ).isValid,
          isFalse,
        );
      },
    );

    test(
      'the classic: ₹100 among 3 -> 33.34 / 33.33 / 33.33, deterministic',
      () {
        final a = SplitCalculator.calculate(
          total: 10000,
          type: SplitType.equal,
          inputs: {'c': 1, 'a': 1, 'b': 1},
        );
        final b = SplitCalculator.calculate(
          total: 10000,
          type: SplitType.equal,
          inputs: {'b': 1, 'c': 1, 'a': 1},
        );
        expect(a.amounts, {'a': 3334, 'b': 3333, 'c': 3333});
        expect(b.amounts, a.amounts);
      },
    );
  });
}
