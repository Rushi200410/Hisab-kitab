import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/debt_simplifier.dart';
import '../../core/money.dart';
import '../../core/upi.dart';
import '../../models/member.dart';
import '../../models/settlement.dart';
import '../../repositories/group_repository.dart';
import '../../services/ai_service.dart';
import '../../state/group_state.dart';
import '../common.dart';

class SummaryTab extends StatelessWidget {
  const SummaryTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<GroupState>();
    final me = s.me;
    final myNet = me == null ? 0 : (s.net[me.id] ?? 0);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        _BalanceBanner(net: myNet),
        if (s.invalidExpenses.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: ListTile(
              leading: Icon(
                Icons.warning_amber,
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
              title: Text(
                '${s.invalidExpenses.length} expense${s.invalidExpenses.length == 1 ? '' : 's'} excluded from balances',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
              subtitle: Text(
                'The server found inconsistent amounts. Open them in Activity and fix or delete them.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        const SectionTitle('Settle up'),
        if (s.plan.isEmpty)
          const EmptyNote('Everyone is settled up 🎉')
        else
          for (final t in s.plan) _TransferTile(transfer: t),
        const SizedBox(height: 20),
        const SectionTitle('Balances'),
        for (final m in s.members)
          _BalanceRow(member: m, net: s.net[m.id] ?? 0),
        const SizedBox(height: 20),
        const AiSummaryCard(),
      ],
    );
  }
}

class _BalanceBanner extends StatelessWidget {
  const _BalanceBanner({required this.net});
  final int net;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final String text;
    final Color bg;
    final Color fg;
    if (net > 0) {
      text = 'You are owed ${Money.format(net)}';
      bg = positiveColor(context).withOpacity(0.15);
      fg = positiveColor(context);
    } else if (net < 0) {
      text = 'You owe ${Money.format(-net)}';
      bg = cs.error.withOpacity(0.12);
      fg = cs.error;
    } else {
      text = 'You\'re all settled up';
      bg = cs.surfaceContainerHighest;
      fg = cs.onSurfaceVariant;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Icon(
            net > 0
                ? Icons.south_west
                : (net < 0 ? Icons.north_east : Icons.check_circle),
            color: fg,
            size: 32,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(color: fg, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _BalanceRow extends StatelessWidget {
  const _BalanceRow({required this.member, required this.net});
  final Member member;
  final int net;

  @override
  Widget build(BuildContext context) {
    final s = context.read<GroupState>();
    final isMe = member.id == s.me?.id;
    final Color color = net > 0
        ? positiveColor(context)
        : (net < 0
              ? negativeColor(context)
              : Theme.of(context).colorScheme.outline);
    final String label = net > 0
        ? (isMe
              ? 'you are owed ${Money.format(net)}'
              : 'gets back ${Money.format(net)}')
        : (net < 0
              ? (isMe
                    ? 'you owe ${Money.format(-net)}'
                    : 'owes ${Money.format(-net)}')
              : 'settled up');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(child: Text(initials(member.name))),
      title: Text(isMe ? '${member.name} (you)' : member.name),
      trailing: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _TransferTile extends StatelessWidget {
  const _TransferTile({required this.transfer});
  final Transfer transfer;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<GroupState>();
    final meId = s.me?.id;
    final from = s.nameOf(transfer.from);
    final to = s.objectName(transfer.to);
    final verb = transfer.from == meId ? 'pay' : 'pays';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.arrow_forward)),
        title: Text('$from $verb $to'),
        subtitle: Text(
          transfer.from == meId
              ? 'Tap to pay or record'
              : 'Tap to record a payment',
        ),
        trailing: Text(
          Money.format(transfer.amount),
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        onTap: () => showSettleSheet(context, transfer),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Settle-up sheet: one-tap UPI + record cash/UPI payment
// ---------------------------------------------------------------------------

void showSettleSheet(BuildContext context, Transfer t) {
  final s = context.read<GroupState>();
  if (s.archived) {
    showSnack(context, 'This group is archived (read-only).');
    return;
  }
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => ChangeNotifierProvider<GroupState>.value(
      value: s,
      child: SettleSheet(transfer: t),
    ),
  );
}

class SettleSheet extends StatefulWidget {
  const SettleSheet({super.key, required this.transfer});
  final Transfer transfer;

  @override
  State<SettleSheet> createState() => _SettleSheetState();
}

class _SettleSheetState extends State<SettleSheet> {
  late final TextEditingController _amount;
  String _method = 'upi';
  bool _launched = false;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(text: Money.input(widget.transfer.amount));
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<String?> _askUpiId(Member to) async {
    final ctrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${to.name}\'s UPI ID'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          autocorrect: false,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(hintText: 'name@bank'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final v = ctrl.text.trim();
              if (isValidUpiId(v)) Navigator.pop(ctx, v);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result != null && mounted) {
      final s = context.read<GroupState>();
      context.read<GroupRepository>().updateMember(
        s.groupId,
        Member(
          id: to.id,
          name: to.name,
          email: to.email,
          phone: to.phone,
          upiId: result,
        ),
      );
    }
    return result;
  }

  Future<void> _payViaUpi() async {
    final s = context.read<GroupState>();
    final to = s.memberById(widget.transfer.to);
    if (to == null) return;
    final amount = Money.parse(_amount.text) ?? 0;
    if (amount <= 0) {
      showSnack(context, 'Enter a valid amount');
      return;
    }
    var upi = to.upiId;
    if (upi == null || upi.isEmpty) {
      upi = await _askUpiId(to);
      if (upi == null) return;
    }
    final uri = buildUpiUri(
      upiId: upi,
      name: to.name,
      amountPaise: amount,
      note: 'Hisab-Kitab ${s.group?.name ?? ''}'.trim(),
    );
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) throw Exception('no UPI app');
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: upi));
      if (mounted) {
        showSnack(
          context,
          'No UPI app opened. UPI ID copied — pay ${Money.format(amount)} manually, then record it.',
        );
      }
    }
    if (mounted) setState(() => _launched = true);
  }

  void _record() {
    final s = context.read<GroupState>();
    final amount = Money.parse(_amount.text) ?? 0;
    if (amount <= 0) {
      showSnack(context, 'Enter a valid amount');
      return;
    }
    final now = DateTime.now();
    final me = s.me;
    context.read<GroupRepository>().addSettlement(
      s.groupId,
      Settlement(
        id: '',
        fromId: widget.transfer.from,
        toId: widget.transfer.to,
        amount: amount,
        method: _method,
        date: now,
        createdBy: s.myUid,
        createdAt: now,
        note: me == null ? null : 'Recorded by ${me.name}',
      ),
    );
    Navigator.pop(context);
    showSnack(context, 'Payment recorded');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<GroupState>();
    final t = widget.transfer;
    final iPay = t.from == s.me?.id;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${s.nameOf(t.from)} ${iPay ? 'pay' : 'pays'} ${s.objectName(t.to)}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: '₹ ',
              ),
            ),
            const SizedBox(height: 16),
            if (iPay) ...[
              FilledButton.icon(
                icon: const Icon(Icons.account_balance_wallet),
                label: const Text('Pay via UPI app'),
                onPressed: _payViaUpi,
              ),
              if (_launched)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'After paying, tap "Record payment" below so balances update.',
                    style: TextStyle(color: cs.primary),
                  ),
                ),
              const SizedBox(height: 16),
              const Divider(),
            ],
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'upi',
                  label: Text('UPI'),
                  icon: Icon(Icons.qr_code),
                ),
                ButtonSegment(
                  value: 'cash',
                  label: Text('Cash'),
                  icon: Icon(Icons.payments),
                ),
              ],
              selected: {_method},
              onSelectionChanged: (v) => setState(() => _method = v.first),
            ),
            const SizedBox(height: 12),
            _launched
                ? FilledButton(
                    onPressed: _record,
                    child: const Text('Record payment'),
                  )
                : OutlinedButton(
                    onPressed: _record,
                    child: const Text('Record cash / UPI payment'),
                  ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// AI trip summary
// ---------------------------------------------------------------------------

class AiSummaryCard extends StatefulWidget {
  const AiSummaryCard({super.key});

  @override
  State<AiSummaryCard> createState() => _AiSummaryCardState();
}

class _AiSummaryCardState extends State<AiSummaryCard> {
  String? _summary;
  bool _busy = false;
  String? _error;

  Future<void> _run() async {
    final s = context.read<GroupState>();
    if (s.expenses.isEmpty) {
      showSnack(context, 'Add some expenses first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final text = await context.read<AiService>().tripSummary(
        s.toReport().toDigest(),
      );
      if (mounted) setState(() => _summary = text);
    } on AiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      color: cs.primaryContainer.withOpacity(0.45),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, color: cs.primary),
                const SizedBox(width: 8),
                Text(
                  'AI trip summary',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_summary == null && !_busy)
              const Text(
                'Get a short, shareable recap of this trip: totals, top spends, who covered what.\n\nPrivacy: this sends the trip\'s member names and expense list to our AI provider to write the summary.',
              ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(),
              ),
            if (_summary != null) SelectableText(_summary!),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: cs.error)),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(
                    _summary == null ? 'Summarize trip' : 'Regenerate',
                  ),
                  onPressed: _busy ? null : _run,
                ),
                if (_summary != null)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.share),
                    label: const Text('Share'),
                    onPressed: () => Share.share(_summary!),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
