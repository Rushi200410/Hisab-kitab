import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/categories.dart';
import '../../core/money.dart';
import '../../models/expense.dart';
import '../../models/history_entry.dart';
import '../../repositories/group_repository.dart';
import '../../state/group_state.dart';
import '../common.dart';
import 'add_expense_screen.dart';
import 'group_screen.dart';

class ExpenseDetailScreen extends StatefulWidget {
  const ExpenseDetailScreen({super.key, required this.expenseId});
  final String expenseId;

  @override
  State<ExpenseDetailScreen> createState() => _ExpenseDetailScreenState();
}

class _ExpenseDetailScreenState extends State<ExpenseDetailScreen> {
  late final Stream<List<HistoryEntry>> _history;

  @override
  void initState() {
    super.initState();
    final s = context.read<GroupState>();
    _history = context.read<GroupRepository>().watchHistory(
      s.groupId,
      widget.expenseId,
    );
  }

  Expense? _find(GroupState s) {
    for (final e in s.allExpenses) {
      if (e.id == widget.expenseId) return e;
    }
    return null;
  }

  Future<void> _delete(GroupState s, Expense e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete expense?'),
        content: const Text(
          'It will be removed from balances. You can restore it later from its history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    context.read<GroupRepository>().setExpenseDeleted(
      s.groupId,
      e,
      deleted: true,
      byUid: s.myUid,
      byName: s.myName,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<GroupState>();
    final e = _find(s);
    if (e == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyNote('Expense not found.'),
      );
    }
    final cs = Theme.of(context).colorScheme;
    final cat = Categories.byId(e.category);

    final splitIds = e.splits.keys.toList()
      ..sort(
        (a, b) => s
            .plainName(a)
            .toLowerCase()
            .compareTo(s.plainName(b).toLowerCase()),
      );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Expense'),
        actions: [
          if (!e.deleted && !s.archived)
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () =>
                  pushWithGroupState(context, AddExpenseScreen(existing: e)),
            ),
          if (!e.deleted && !s.archived)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(s, e),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              CategoryAvatar(e.category, dimmed: e.deleted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.description,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      '${cat.label} · ${DateFormat('d MMM yyyy').format(e.date)}',
                      style: TextStyle(color: cs.outline),
                    ),
                  ],
                ),
              ),
              if (e.pending) const PendingBadge(),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            Money.format(e.amount),
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.bold,
              decoration: e.deleted ? TextDecoration.lineThrough : null,
            ),
          ),
          if (e.deleted) ...[
            const SizedBox(height: 8),
            Card(
              color: cs.errorContainer,
              child: ListTile(
                leading: Icon(Icons.delete, color: cs.onErrorContainer),
                title: Text(
                  'This expense was deleted',
                  style: TextStyle(color: cs.onErrorContainer),
                ),
                trailing: TextButton(
                  onPressed: () =>
                      context.read<GroupRepository>().setExpenseDeleted(
                        s.groupId,
                        e,
                        deleted: false,
                        byUid: s.myUid,
                        byName: s.myName,
                      ),
                  child: const Text('Restore'),
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          const SectionTitle('Paid by'),
          for (final p in e.payers.entries)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(s.nameOf(p.key)),
              trailing: Text(Money.format(p.value)),
            ),
          const SizedBox(height: 12),
          SectionTitle('Split (${e.splitType.label})'),
          for (final id in splitIds)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(s.nameOf(id)),
              trailing: Text(Money.format(e.splits[id] ?? 0)),
            ),
          const SizedBox(height: 20),
          const SectionTitle('History'),
          StreamBuilder<List<HistoryEntry>>(
            stream: _history,
            builder: (context, snap) {
              if (!snap.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(8),
                  child: LinearProgressIndicator(),
                );
              }
              final list = snap.data!;
              if (list.isEmpty) return const EmptyNote('No history yet.');
              final fmt = DateFormat('d MMM, h:mm a');
              return Column(
                children: [
                  for (final h in list)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(_iconFor(h.action), size: 20),
                      title: Text(h.summary),
                      subtitle: Text(
                        '${h.byUid == s.myUid ? 'You' : h.byName} · ${fmt.format(h.at)}',
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  IconData _iconFor(String action) {
    switch (action) {
      case 'created':
        return Icons.add_circle_outline;
      case 'deleted':
        return Icons.delete_outline;
      case 'restored':
        return Icons.restore;
      default:
        return Icons.edit_outlined;
    }
  }
}
