/// One peer-to-peer payment in the simplified settlement plan.
class Transfer {
  const Transfer(this.from, this.to, this.amount);
  final String from; // member id who pays
  final String to; // member id who receives
  final int amount; // paise, always > 0

  @override
  String toString() => 'Transfer($from -> $to, $amount)';
}

/// Greedy min-cash-flow: repeatedly match the largest debtor with the largest
/// creditor and settle the smaller of the two. This yields at most (n - 1)
/// transfers for n members with a non-zero balance, and every transfer fully
/// clears at least one person.
class DebtSimplifier {
  DebtSimplifier._();

  /// [netBalances]: memberId -> (totalPaid - totalOwed), after settlements.
  /// Positive = is owed money, negative = owes money.
  static List<Transfer> simplify(Map<String, int> netBalances) {
    final creditors = <String, int>{};
    final debtors = <String, int>{};
    netBalances.forEach((id, bal) {
      if (bal > 0) {
        creditors[id] = bal;
      } else if (bal < 0) {
        debtors[id] = -bal;
      }
    });

    final result = <Transfer>[];
    while (creditors.isNotEmpty && debtors.isNotEmpty) {
      final c = _largest(creditors);
      final d = _largest(debtors);
      final cAmt = creditors[c]!;
      final dAmt = debtors[d]!;
      final amt = cAmt < dAmt ? cAmt : dAmt;

      result.add(Transfer(d, c, amt));

      if (cAmt == amt) {
        creditors.remove(c);
      } else {
        creditors[c] = cAmt - amt;
      }
      if (dAmt == amt) {
        debtors.remove(d);
      } else {
        debtors[d] = dAmt - amt;
      }
    }
    return result;
  }

  /// Largest value; ties broken by smallest id so every device computes
  /// the identical plan.
  static String _largest(Map<String, int> m) {
    String? best;
    int bestVal = -1;
    for (final e in m.entries) {
      if (best == null ||
          e.value > bestVal ||
          (e.value == bestVal && e.key.compareTo(best) < 0)) {
        best = e.key;
        bestVal = e.value;
      }
    }
    return best!;
  }
}
