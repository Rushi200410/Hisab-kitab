import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_kitab/core/balance_engine.dart';
import 'package:hisab_kitab/core/debt_simplifier.dart';
import 'package:hisab_kitab/models/expense.dart';
import 'package:hisab_kitab/models/settlement.dart';

Expense _exp(
  String id,
  int amount,
  Map<String, int> payers,
  Map<String, int> splits, {
  bool deleted = false,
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
);

void main() {
  test('simplifies a chain A->B->C into a single payment', () {
    // A owes B 100, B owes C 100  => net: A -100, B 0, C +100
    final t = DebtSimplifier.simplify({'A': -10000, 'B': 0, 'C': 10000});
    expect(t.length, 1);
    expect(t.first.from, 'A');
    expect(t.first.to, 'C');
    expect(t.first.amount, 10000);
  });

  test('transfers settle everyone to zero and need at most n-1 payments', () {
    final net = {'A': 45000, 'B': -30000, 'C': -20000, 'D': 5000};
    final t = DebtSimplifier.simplify(net);
    expect(t.length <= 3, isTrue);
    final after = Map<String, int>.of(net);
    for (final x in t) {
      after[x.from] = after[x.from]! + x.amount;
      after[x.to] = after[x.to]! - x.amount;
    }
    expect(after.values.every((v) => v == 0), isTrue);
  });

  test('empty / settled groups need no transfers', () {
    expect(DebtSimplifier.simplify({'A': 0, 'B': 0}), isEmpty);
    expect(DebtSimplifier.simplify({}), isEmpty);
  });

  test(
    'net balances = paid - owed, with settlements and deleted items ignored',
    () {
      final expenses = [
        // A paid 900 for A, B, C equally
        _exp('e1', 90000, {'A': 90000}, {'A': 30000, 'B': 30000, 'C': 30000}),
        // B paid 300 for B and C, but this one is deleted
        _exp(
          'e2',
          30000,
          {'B': 30000},
          {'B': 15000, 'C': 15000},
          deleted: true,
        ),
      ];
      final settlements = [
        Settlement(
          id: 's1',
          fromId: 'B',
          toId: 'A',
          amount: 10000,
          method: 'cash',
          date: DateTime(2026, 1, 2),
          createdBy: 'u',
          createdAt: DateTime(2026, 1, 2),
        ),
      ];
      final net = BalanceEngine.netBalances(
        memberIds: ['A', 'B', 'C'],
        expenses: expenses,
        settlements: settlements,
      );
      expect(net['A'], 60000 - 10000); // is owed 600, B already paid back 100
      expect(net['B'], -30000 + 10000);
      expect(net['C'], -30000);
      expect(net.values.fold<int>(0, (a, b) => a + b), 0);
    },
  );
}
