import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/balance_engine.dart';
import '../core/debt_simplifier.dart';
import '../models/expense.dart';
import '../models/group.dart';
import '../models/member.dart';
import '../models/settlement.dart';
import '../repositories/group_repository.dart';
import '../services/export_service.dart';

/// Live state for one group screen: members, expenses, settlements, computed
/// balances and the simplified settlement plan. Recomputed on every change,
/// including changes made offline.
class GroupState extends ChangeNotifier {
  GroupState(this.repo, this.groupId, this.myUid, this.myName);

  final GroupRepository repo;
  final String groupId;
  final String myUid;
  final String myName;

  Group? group;
  List<Member> members = const [];
  List<Expense> allExpenses = const [];
  List<Settlement> allSettlements = const [];
  Map<String, int> net = const {};
  List<Transfer> plan = const [];
  String? error;

  bool _gotGroup = false;
  bool _gotMembers = false;
  bool _gotExpenses = false;
  bool _gotSettlements = false;
  final List<StreamSubscription<dynamic>> _subs = [];

  bool get loaded =>
      _gotGroup && _gotMembers && _gotExpenses && _gotSettlements;

  /// Expenses that count towards balances (not deleted, not flagged by the server validator).
  List<Expense> get expenses =>
      allExpenses.where((e) => !e.deleted && !e.invalid).toList();

  /// Records the server flagged as inconsistent (excluded from balances).
  List<Expense> get invalidExpenses =>
      allExpenses.where((e) => !e.deleted && e.invalid).toList();

  bool get archived => group?.archived ?? false;

  bool get iAmCreator => group != null && group!.createdBy == myUid;
  List<Settlement> get settlements =>
      allSettlements.where((s) => !s.deleted && !s.invalid).toList();

  bool get hasPending =>
      (group?.pending ?? false) ||
      members.any((m) => m.pending) ||
      allExpenses.any((e) => e.pending) ||
      allSettlements.any((s) => s.pending);

  Member? get me {
    for (final m in members) {
      if (m.uid == myUid) return m;
    }
    return null;
  }

  Member? memberById(String id) {
    for (final m in members) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// Display name for UI: "You" for the signed-in user.
  String nameOf(String id) {
    if (id == me?.id) return 'You';
    return memberById(id)?.name ?? 'Unknown';
  }

  /// Name as the object of a sentence ("Rahul pays you").
  String objectName(String id) => id == me?.id ? 'you' : nameOf(id);

  /// Real name, for exports / AI digest.
  String plainName(String id) => memberById(id)?.name ?? 'Unknown';

  void start() {
    _subs.add(
      repo.watchGroup(groupId).listen((g) {
        group = g;
        _gotGroup = true;
        notifyListeners();
      }, onError: _onError),
    );
    _subs.add(
      repo.watchMembers(groupId).listen((l) {
        members = l
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
        _gotMembers = true;
        _recompute();
      }, onError: _onError),
    );
    _subs.add(
      repo.watchExpenses(groupId).listen((l) {
        allExpenses = l;
        _gotExpenses = true;
        _recompute();
      }, onError: _onError),
    );
    _subs.add(
      repo.watchSettlements(groupId).listen((l) {
        allSettlements = l;
        _gotSettlements = true;
        _recompute();
      }, onError: _onError),
    );
  }

  void _onError(Object e) {
    error = e.toString();
    notifyListeners();
  }

  void _recompute() {
    net = BalanceEngine.netBalances(
      memberIds: members.map((m) => m.id),
      expenses: allExpenses,
      settlements: allSettlements,
    );
    plan = DebtSimplifier.simplify(net);
    notifyListeners();
  }

  ReportData toReport() => ReportData(
    groupName: group?.name ?? 'Group',
    members: List.of(members),
    expenses: expenses,
    settlements: settlements,
    net: Map.of(net),
    plan: List.of(plan),
  );

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
