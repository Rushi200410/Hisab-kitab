import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_kitab/core/debt_simplifier.dart';

Map<String, int> _apply(Map<String, int> net, List<Transfer> plan) {
  final after = Map<String, int>.of(net);
  for (final t in plan) {
    after[t.from] = after[t.from]! + t.amount; // payer's debt shrinks
    after[t.to] = after[t.to]! - t.amount; // receiver is owed less
  }
  return after;
}

/// Random balances that sum to zero (like any real group).
Map<String, int> _randomNet(Random r, int n, int maxAmount) {
  final net = <String, int>{};
  var sum = 0;
  for (var i = 0; i < n - 1; i++) {
    final v = r.nextInt(maxAmount * 2 + 1) - maxAmount;
    // make ~25% of members exactly settled to exercise zero balances
    net['m$i'] = r.nextInt(4) == 0 ? 0 : v;
    sum += net['m$i']!;
  }
  net['m${n - 1}'] = -sum;
  return net;
}

void main() {
  group('DebtSimplifier (property tests, 600 random groups)', () {
    test('plan always settles every balance to exactly zero', () {
      final r = Random(42);
      for (var trial = 0; trial < 600; trial++) {
        final n = 2 + r.nextInt(29); // 2..30 members
        final net = _randomNet(r, n, 500000);
        final plan = DebtSimplifier.simplify(net);
        final after = _apply(net, plan);
        expect(after.values.every((v) => v == 0), isTrue);
      }
    });

    test('at most (non-zero members - 1) transfers, all amounts positive', () {
      final r = Random(7);
      for (var trial = 0; trial < 600; trial++) {
        final n = 2 + r.nextInt(29);
        final net = _randomNet(r, n, 100000);
        final plan = DebtSimplifier.simplify(net);
        final nonZero = net.values.where((v) => v != 0).length;
        expect(plan.length <= (nonZero == 0 ? 0 : nonZero - 1), isTrue);
        expect(plan.every((t) => t.amount > 0), isTrue);
        expect(plan.every((t) => t.from != t.to), isTrue);
      }
    });

    test('nobody both pays and receives (no pointless chains)', () {
      final r = Random(99);
      for (var trial = 0; trial < 300; trial++) {
        final net = _randomNet(r, 2 + r.nextInt(20), 100000);
        final plan = DebtSimplifier.simplify(net);
        final payers = plan.map((t) => t.from).toSet();
        final receivers = plan.map((t) => t.to).toSet();
        expect(payers.intersection(receivers).isEmpty, isTrue);
      }
    });

    test('result does not depend on map insertion order (every phone shows the same plan)', () {
      final r = Random(5);
      for (var trial = 0; trial < 100; trial++) {
        final net = _randomNet(r, 12, 50000);
        final keys = net.keys.toList()..shuffle(Random(trial));
        final shuffled = {for (final k in keys) k: net[k]!};
        final a = DebtSimplifier.simplify(net)
            .map((t) => t.toString())
            .toList();
        final b = DebtSimplifier.simplify(shuffled)
            .map((t) => t.toString())
            .toList();
        expect(a, b);
      }
    });

    test('example from the spec: two debtors pay one creditor', () {
      // A owes 450, C owes 250, B is owed 700
      final plan = DebtSimplifier.simplify({
        'A': -45000,
        'B': 70000,
        'C': -25000,
      });
      expect(plan.length, 2);
      expect(plan.map((t) => '${t.from}>${t.to}:${t.amount}').toSet(), {
        'A>B:45000',
        'C>B:25000',
      });
    });

    test('multiple creditors and debtors, one paisa edge cases', () {
      final plan = DebtSimplifier.simplify({'A': 1, 'B': -1, 'C': 0});
      expect(plan.length, 1);
      expect(plan.first.amount, 1);
      final big = DebtSimplifier.simplify({'A': -3, 'B': -3, 'C': 3, 'D': 3});
      expect(
        _apply({
          'A': -3,
          'B': -3,
          'C': 3,
          'D': 3,
        }, big).values.every((v) => v == 0),
        isTrue,
      );
      expect(big.length <= 3, isTrue);
    });
  });
}
