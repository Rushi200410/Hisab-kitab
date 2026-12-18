import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../models/expense.dart';
import '../../models/settlement.dart';
import '../../repositories/group_repository.dart';
import '../../state/group_state.dart';
import '../common.dart';
import 'expense_detail_screen.dart';
import 'group_screen.dart';

class _FeedItem {
  _FeedItem.expense(Expense e)
    : expense = e,
      settlement = null,
      date = e.date,
      created = e.createdAt;
  _FeedItem.settlement(Settlement s)
    : expense = null,
      settlement = s,
      date = s.date,
      created = s.createdAt;

  final Expense? expense;
  final Settlement? settlement;
  final DateTime date;
  final DateTime created;
}

class ActivityTab extends StatelessWidget {
  const ActivityTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<GroupState>();
    final items =
        <_FeedItem>[
          for (final e in s.allExpenses) _FeedItem.expense(e),
          for (final x in s.allSettlements) _FeedItem.settlement(x),
        ]..sort((a, b) {
          final c = b.date.compareTo(a.date);
          return c != 0 ? c : b.created.compareTo(a.created);
        });

    if (items.isEmpty) {
      return const EmptyNote(
        'No expenses yet.\nTap "Add expense" to log the first one.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 96),
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final it = items[i];
        return it.expense != null
            ? _ExpenseTile(expense: it.expense!)
            : _SettlementTile(settlement: it.settlement!);
      },
    );
  }
}

final DateFormat _dayFmt = DateFormat('d MMM');

class _ExpenseTile extends StatelessWidget {
  const _ExpenseTile({required this.expense});
  final Expense expense;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<GroupState>();
    final e = expense;
    final meId = s.me?.id;

    final String payerText = e.payers.length == 1
        ? '${s.nameOf(e.payers.keys.first)} paid'
        : '${e.payers.length} people paid';

    String trailingTop;
    String trailingBottom;
    Color color = Theme.of(context).colorScheme.outline;
    if (meId == null) {
      trailingTop = '';
      trailingBottom = '';
    } else {
      final delta = (e.payers[meId] ?? 0) - (e.splits[meId] ?? 0);
      if (delta > 0) {
        trailingTop = 'you lent';
        trailingBottom = Money.format(delta);
        color = positiveColor(context);
      } else if (delta < 0) {
        trailingTop = 'you borrowed';
        trailingBottom = Money.format(-delta);
        color = negativeColor(context);
      } else {
        trailingTop = (e.splits[meId] ?? 0) == 0 && (e.payers[meId] ?? 0) == 0
            ? 'not involved'
            : 'even';
        trailingBottom = '';
      }
    }

    final deletedStyle = e.deleted
        ? TextStyle(
            decoration: TextDecoration.lineThrough,
            color: Theme.of(context).colorScheme.outline,
          )
        : null;

    return ListTile(
      leading: CategoryAvatar(e.category, dimmed: e.deleted),
      title: Text(
        e.description,
        style: deletedStyle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        e.invalid && !e.deleted
            ? 'Excluded: ${e.invalidReason ?? 'inconsistent amounts'}'
            : e.deleted
            ? 'Deleted · ${_dayFmt.format(e.date)}'
            : '$payerText ${Money.format(e.amount)} · ${_dayFmt.format(e.date)}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (e.pending)
            const Padding(
              padding: EdgeInsets.only(right: 8),
              child: PendingBadge(),
            ),
          if (!e.deleted)
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(trailingTop, style: TextStyle(fontSize: 11, color: color)),
                if (trailingBottom.isNotEmpty)
                  Text(
                    trailingBottom,
                    style: TextStyle(color: color, fontWeight: FontWeight.w700),
                  ),
              ],
            ),
        ],
      ),
      onTap: () =>
          pushWithGroupState(context, ExpenseDetailScreen(expenseId: e.id)),
    );
  }
}

class _SettlementTile extends StatelessWidget {
  const _SettlementTile({required this.settlement});
  final Settlement settlement;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<GroupState>();
    final x = settlement;
    final cs = Theme.of(context).colorScheme;
    final from = s.nameOf(x.fromId);
    final style = x.deleted
        ? TextStyle(decoration: TextDecoration.lineThrough, color: cs.outline)
        : null;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: cs.tertiaryContainer,
        child: Icon(
          x.method == 'upi' ? Icons.qr_code : Icons.payments,
          color: cs.onTertiaryContainer,
        ),
      ),
      title: Text('$from paid ${s.objectName(x.toId)}', style: style),
      subtitle: Text(
        '${x.deleted ? 'Deleted · ' : 'Payment · '}${x.method.toUpperCase()} · ${_dayFmt.format(x.date)}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (x.pending)
            const Padding(
              padding: EdgeInsets.only(right: 8),
              child: PendingBadge(),
            ),
          Text(
            Money.format(x.amount),
            style:
                style?.copyWith(fontWeight: FontWeight.bold) ??
                const TextStyle(fontWeight: FontWeight.bold),
          ),
          if (!x.deleted)
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v != 'delete') return;
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Delete this payment?'),
                    content: const Text('Balances will be recalculated.'),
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
                if (ok == true && context.mounted) {
                  context.read<GroupRepository>().setSettlementDeleted(
                    s.groupId,
                    x.id,
                    true,
                  );
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'delete', child: Text('Delete payment')),
              ],
            ),
        ],
      ),
    );
  }
}
