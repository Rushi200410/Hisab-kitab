import '../models/expense.dart';
import '../models/settlement.dart';

/// Net balance = totalPaid - totalOwed (+ settlements). Positive = is owed money.
class BalanceEngine {
  BalanceEngine._();

  static Map<String, int> netBalances({
    required Iterable<String> memberIds,
    required Iterable<Expense> expenses,
    required Iterable<Settlement> settlements,
  }) {
    final net = <String, int>{for (final id in memberIds) id: 0};
    for (final e in expenses) {
      if (e.deleted || e.invalid) continue;
      e.payers.forEach((id, v) => net[id] = (net[id] ?? 0) + v);
      e.splits.forEach((id, v) => net[id] = (net[id] ?? 0) - v);
    }
    for (final s in settlements) {
      if (s.deleted || s.invalid) continue;
      // The payer has handed over money => they are owed more / owe less.
      net[s.fromId] = (net[s.fromId] ?? 0) + s.amount;
      net[s.toId] = (net[s.toId] ?? 0) - s.amount;
    }
    return net;
  }

  static Map<String, int> paidTotals(Iterable<Expense> expenses) {
    final out = <String, int>{};
    for (final e in expenses) {
      if (e.deleted || e.invalid) continue;
      e.payers.forEach((id, v) => out[id] = (out[id] ?? 0) + v);
    }
    return out;
  }

  static Map<String, int> owedTotals(Iterable<Expense> expenses) {
    final out = <String, int>{};
    for (final e in expenses) {
      if (e.deleted || e.invalid) continue;
      e.splits.forEach((id, v) => out[id] = (out[id] ?? 0) + v);
    }
    return out;
  }

  static Map<String, int> categoryTotals(Iterable<Expense> expenses) {
    final out = <String, int>{};
    for (final e in expenses) {
      if (e.deleted || e.invalid) continue;
      out[e.category] = (out[e.category] ?? 0) + e.amount;
    }
    return out;
  }
}
