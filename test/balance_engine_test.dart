import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_kitab/core/balance_engine.dart';
import 'package:hisab_kitab/core/debt_simplifier.dart';
import 'package:hisab_kitab/models/expense.dart';
import 'package:hisab_kitab/models/settlement.dart';

Expense exp(
  String id,
  int amount,
  Map<String, int> payers,
  Map<String, int> splits, {
  bool deleted = false,
  bool invalid = false,
  int rev = 1,
}) => Expense(
  id: id,
  description: id,
  amount: amount,
  category: 'food',
  date: DateTime(2026, 1, 1),
  payers: payers,
  splitType: SplitType.exact,
  splitInputs: splits,
  splits: splits,
  createdBy: 'u',
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
  deleted: deleted,
  invalid: invalid,
  rev: rev,
);

Settlement pay(
  String from,
  String to,
  int amount, {
  bool deleted = false,
  bool invalid = false,
}) => Settlement(
  id: '$from$to$amount',
  fromId: from,
  toId: to,
  amount: amount,
  method: 'upi',
  date: DateTime(2026, 1, 2),
  createdBy: 'u',
  createdAt: DateTime(2026, 1, 2),
  deleted: deleted,
  invalid: invalid,
);

Map<String, int> net(List<Expense> e, [List<Settlement> s = const []]) =>
    BalanceEngine.netBalances(
      memberIds: ['A', 'B', 'C', 'D'],
      expenses: e,
      settlements: s,
    );

void main() {
  group('BalanceEngine', () {
    test('multi-payer expense: two people pay, everyone shares equally', () {
      // 1200 paid 700 by A + 500 by B, split equally between A,B,C,D (300 each)
      final n = net([
        exp(
          'e',
          120000,
          {'A': 70000, 'B': 50000},
          {'A': 30000, 'B': 30000, 'C': 30000, 'D': 30000},
        ),
      ]);
      expect(n, {'A': 40000, 'B': 20000, 'C': -30000, 'D': -30000});
      expect(n.values.fold<int>(0, (a, b) => a + b), 0);
    });

    test('deleted expenses and settlements have no effect', () {
      final base = net([
        exp('e1', 90000, {'A': 90000}, {'A': 30000, 'B': 30000, 'C': 30000}),
      ]);
      final withDeleted = net(
        [
          exp('e1', 90000, {'A': 90000}, {'A': 30000, 'B': 30000, 'C': 30000}),
          exp(
            'e2',
            50000,
            {'B': 50000},
            {'B': 25000, 'C': 25000},
            deleted: true,
          ),
        ],
        [pay('C', 'A', 10000, deleted: true)],
      );
      expect(withDeleted, base);
    });

    test('server-flagged (invalid) expenses and payments are ignored', () {
      final good = exp(
        'e1',
        90000,
        {'A': 90000},
        {'A': 30000, 'B': 30000, 'C': 30000},
      );
      final bad = exp('e2', 90000, {'A': 90000}, {'B': 10000}, invalid: true);
      expect(net([good, bad]), net([good]));
      expect(net([good], [pay('B', 'A', 5000, invalid: true)]), net([good]));
    });

    test('editing an expense changes balances exactly by the difference', () {
      final before = exp(
        'e',
        90000,
        {'A': 90000},
        {'A': 30000, 'B': 30000, 'C': 30000},
      );
      final after = exp(
        'e',
        120000,
        {'A': 120000},
        {'A': 40000, 'B': 40000, 'C': 40000},
        rev: 2,
      );
      final nb = net([before]), na = net([after]);
      expect(na['A']! - nb['A']!, 20000);
      expect(na['B']! - nb['B']!, -10000);
      expect(na['C']! - nb['C']!, -10000);
    });

    test('settlements: paying back reduces both sides, full plan then reaches zero', () {
      final e = exp(
        'e',
        90000,
        {'A': 90000},
        {'A': 30000, 'B': 30000, 'C': 30000},
      );
      var n = net([e]);
      expect(n['B'], -30000);
      n = net([e], [pay('B', 'A', 30000)]);
      expect(n['B'], 0);
      expect(n['A'], 30000);
      // apply the remaining simplified plan
      final plan = DebtSimplifier.simplify(n);
      final settled = net(
        [e],
        [pay('B', 'A', 30000), ...plan.map((t) => pay(t.from, t.to, t.amount))],
      );
      expect(settled.values.every((v) => v == 0), isTrue);
    });

    test('totals per member and per category', () {
      final es = [
        exp('e1', 100000, {'A': 100000}, {'A': 50000, 'B': 50000}),
        exp('e2', 20000, {'B': 20000}, {'A': 10000, 'B': 10000}),
      ];
      expect(BalanceEngine.paidTotals(es), {'A': 100000, 'B': 20000});
      expect(BalanceEngine.owedTotals(es), {'A': 60000, 'B': 60000});
      expect(BalanceEngine.categoryTotals(es), {'food': 120000});
    });

    test('a ₹1 expense split between 3 never creates or loses a paisa across a large history', () {
      final es = <Expense>[];
      for (var i = 0; i < 300; i++) {
        es.add(exp('e$i', 100, {'A': 100}, {'A': 34, 'B': 33, 'C': 33}));
      }
      final n = net(es);
      expect(n.values.fold<int>(0, (a, b) => a + b), 0);
      expect(
        DebtSimplifier.simplify(n).fold<int>(0, (a, b) => a + b.amount),
        300 * 66,
      );
    });
  });
}
