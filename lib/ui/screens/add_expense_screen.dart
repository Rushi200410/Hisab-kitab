import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/categories.dart';
import '../../core/money.dart';
import '../../core/split_calculator.dart';
import '../../models/expense.dart';
import '../../repositories/group_repository.dart';
import '../../services/ai_service.dart';
import '../../state/group_state.dart';
import '../common.dart';

/// Add or edit an expense. Everything is validated live, and Save stays
/// disabled until the split adds up exactly to the bill.
class AddExpenseScreen extends StatefulWidget {
  const AddExpenseScreen({super.key, this.existing});
  final Expense? existing;

  @override
  State<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends State<AddExpenseScreen> {
  late final GroupState _gs;

  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _aiCtrl = TextEditingController();

  String _category = 'food';
  DateTime _date = DateTime.now();

  bool _multiPayer = false;
  String? _payerId;
  final Map<String, TextEditingController> _payerCtrls = {};

  SplitType _type = SplitType.equal;
  final Set<String> _selected = {};
  final Map<String, TextEditingController> _splitCtrls = {};

  bool _aiBusy = false;

  @override
  void initState() {
    super.initState();
    _gs = context.read<GroupState>();
    for (final m in _gs.members) {
      _payerCtrls[m.id] = TextEditingController();
      _splitCtrls[m.id] = TextEditingController();
    }
    _payerId =
        _gs.me?.id ?? (_gs.members.isNotEmpty ? _gs.members.first.id : null);

    final e = widget.existing;
    if (e == null) {
      _selected.addAll(_gs.members.map((m) => m.id));
    } else {
      _prefill(e);
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    _aiCtrl.dispose();
    for (final c in _payerCtrls.values) {
      c.dispose();
    }
    for (final c in _splitCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  static String _bpText(int bp) =>
      bp % 100 == 0 ? '${bp ~/ 100}' : (bp / 100).toStringAsFixed(2);

  void _prefill(Expense e) {
    _amountCtrl.text = Money.input(e.amount);
    _descCtrl.text = e.description;
    _category = e.category;
    _date = e.date;
    _type = e.splitType;
    _selected.addAll(e.splitInputs.keys.where(_splitCtrls.containsKey));
    if (_selected.isEmpty) {
      _selected.addAll(e.splits.keys.where(_splitCtrls.containsKey));
    }
    e.splitInputs.forEach((id, v) {
      final c = _splitCtrls[id];
      if (c == null) return;
      switch (e.splitType) {
        case SplitType.equal:
          break;
        case SplitType.exact:
          c.text = Money.input(v);
          break;
        case SplitType.percent:
          c.text = _bpText(v);
          break;
        case SplitType.shares:
          c.text = '$v';
          break;
      }
    });
    if (e.payers.length == 1) {
      _payerId = e.payers.keys.first;
    } else {
      _multiPayer = true;
      e.payers.forEach((id, v) => _payerCtrls[id]?.text = Money.input(v));
    }
  }

  // ------------------------------------------------------------------ derived values

  int get _total => Money.parse(_amountCtrl.text) ?? 0;

  Map<String, int> _inputs() {
    final out = <String, int>{};
    for (final m in _gs.members) {
      if (!_selected.contains(m.id)) continue;
      final text = (_splitCtrls[m.id]?.text ?? '').trim();
      switch (_type) {
        case SplitType.equal:
          out[m.id] = 1;
          break;
        case SplitType.exact:
          out[m.id] = Money.parse(text) ?? 0;
          break;
        case SplitType.percent:
          final p = double.tryParse(text);
          out[m.id] = p == null ? 0 : (p * 100).round();
          break;
        case SplitType.shares:
          out[m.id] = int.tryParse(text) ?? 0;
          break;
      }
    }
    return out;
  }

  SplitResult _splitResult() =>
      SplitCalculator.calculate(total: _total, type: _type, inputs: _inputs());

  ({Map<String, int> map, String? error}) _payers() {
    final total = _total;
    if (!_multiPayer) {
      if (_payerId == null)
        return (map: <String, int>{}, error: 'Choose who paid');
      return (map: {_payerId!: total}, error: null);
    }
    final out = <String, int>{};
    var sum = 0;
    for (final m in _gs.members) {
      final v = Money.parse(_payerCtrls[m.id]?.text ?? '') ?? 0;
      if (v > 0) {
        out[m.id] = v;
        sum += v;
      }
    }
    if (out.isEmpty) return (map: out, error: 'Enter how much each payer paid');
    if (sum != total) {
      final diff = total - sum;
      return (
        map: out,
        error: diff > 0
            ? 'Payers: ${Money.format(diff)} still to assign'
            : 'Payers: ${Money.format(-diff)} over the total',
      );
    }
    return (map: out, error: null);
  }

  /// First problem found, or null if the expense can be saved.
  String? _validate() {
    if (_total <= 0) return 'Enter the total amount';
    if (_descCtrl.text.trim().isEmpty) return 'Add a description';
    final p = _payers();
    if (p.error != null) return p.error;
    final r = _splitResult();
    if (!r.isValid) return r.error;
    return null;
  }

  // ------------------------------------------------------------------ actions

  void _save() {
    final err = _validate();
    if (err != null) {
      showSnack(context, err);
      return;
    }
    final repo = context.read<GroupRepository>();
    final res = _splitResult();
    final splits = Map<String, int>.of(res.amounts)
      ..removeWhere((_, v) => v <= 0);
    final now = DateTime.now();
    final day = DateTime(_date.year, _date.month, _date.day, 12);
    final old = widget.existing;

    final expense = Expense(
      id: old?.id ?? '',
      description: _descCtrl.text.trim(),
      amount: _total,
      category: _category,
      date: day,
      payers: _payers().map,
      splitType: _type,
      splitInputs: _inputs(),
      splits: splits,
      createdBy: old?.createdBy ?? _gs.myUid,
      createdAt: old?.createdAt ?? now,
      updatedAt: now,
    );

    if (old == null) {
      repo.addExpense(
        _gs.groupId,
        expense,
        byUid: _gs.myUid,
        byName: _gs.myName,
      );
    } else {
      repo.updateExpense(
        _gs.groupId,
        old: old,
        updated: expense,
        byUid: _gs.myUid,
        byName: _gs.myName,
      );
    }
    // Works offline: the write is already in the local cache.
    Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (d != null) setState(() => _date = d);
  }

  String? _matchMember(String raw) {
    final n = raw.trim().toLowerCase();
    if (n.isEmpty) return null;
    if (const {'me', 'i', 'myself', 'you', 'self'}.contains(n))
      return _gs.me?.id;
    for (final m in _gs.members) {
      if (m.name.toLowerCase() == n) return m.id;
    }
    for (final m in _gs.members) {
      final mn = m.name.toLowerCase();
      if (mn.startsWith(n) ||
          n.startsWith(mn) ||
          mn.split(' ').first == n.split(' ').first) {
        return m.id;
      }
    }
    for (final m in _gs.members) {
      if (m.name.toLowerCase().contains(n)) return m.id;
    }
    return null;
  }

  Future<void> _runAi() async {
    final text = _aiCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _aiBusy = true);
    try {
      final p = await context.read<AiService>().parseExpense(
        text: text,
        memberNames: _gs.members.map((m) => m.name).toList(),
        meName: _gs.me?.name ?? _gs.myName,
      );
      if (!mounted) return;
      _applyParsed(p);
    } on AiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _aiBusy = false);
    }
  }

  void _applyParsed(ParsedExpense p) {
    final unknown = <String>[];
    setState(() {
      _amountCtrl.text = Money.input(p.amountPaise);
      _descCtrl.text = p.description;
      _category = p.category;
      _multiPayer = false;

      final payer = _matchMember(p.paidBy);
      if (payer != null) {
        _payerId = payer;
      } else {
        unknown.add(p.paidBy);
      }

      _type = p.splitType;
      _selected.clear();
      for (final c in _splitCtrls.values) {
        c.clear();
      }
      for (final part in p.participants) {
        final id = _matchMember(part.name);
        if (id == null) {
          unknown.add(part.name);
          continue;
        }
        _selected.add(id);
        final v = part.value;
        if (v == null) continue;
        switch (p.splitType) {
          case SplitType.equal:
            break;
          case SplitType.exact:
            _splitCtrls[id]?.text = Money.input((v * 100).round());
            break;
          case SplitType.percent:
            _splitCtrls[id]?.text = v == v.roundToDouble()
                ? '${v.round()}'
                : v.toStringAsFixed(2);
            break;
          case SplitType.shares:
            _splitCtrls[id]?.text = '${v.round()}';
            break;
        }
      }
      if (_selected.isEmpty) {
        _type = SplitType.equal;
        _selected.addAll(_gs.members.map((m) => m.id));
      }
    });
    if (unknown.isNotEmpty) {
      showSnack(
        context,
        'Couldn\'t match: ${unknown.join(', ')}. Please check the form.',
      );
    } else {
      showSnack(context, 'Filled in — check it and tap Save.');
    }
  }

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final editing = widget.existing != null;
    final error = _validate();
    final result = _splitResult();

    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit expense' : 'Add expense')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (!editing) _aiCard(cs),
          TextField(
            controller: _amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: Theme.of(context).textTheme.headlineMedium,
            decoration: const InputDecoration(
              labelText: 'Amount',
              prefixText: '₹ ',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _descCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Description (e.g. Dinner at Fisherman\'s)',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final c in Categories.all)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: Icon(c.icon, size: 18),
                      label: Text(c.label),
                      selected: _category == c.id,
                      onSelected: (_) => setState(() => _category = c.id),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(DateFormat('EEE, d MMM yyyy').format(_date)),
            trailing: const Icon(Icons.edit_calendar_outlined),
            onTap: _pickDate,
          ),
          const Divider(),
          _paidBySection(),
          const Divider(),
          _splitSection(result),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                child: error == null
                    ? Row(
                        key: const ValueKey('ok'),
                        children: [
                          Icon(
                            Icons.check_circle,
                            size: 18,
                            color: positiveColor(context),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Splits add up to ${Money.format(_total)}',
                              style: TextStyle(color: positiveColor(context)),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        key: ValueKey(error),
                        children: [
                          Icon(Icons.info_outline, size: 18, color: cs.error),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              error,
                              style: TextStyle(color: cs.error),
                            ),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: error == null ? _save : null,
                  child: Text(editing ? 'Save changes' : 'Save expense'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _aiCard(ColorScheme cs) {
    return Card(
      color: cs.primaryContainer.withOpacity(0.45),
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, size: 18, color: cs.primary),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'Describe it, AI fills the form (sends your text and member names to our AI provider)',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _aiCtrl,
                    minLines: 1,
                    maxLines: 3,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _runAi(),
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText:
                          'Dinner 1800, I paid, split with Rahul and Priya',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _aiBusy
                    ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : IconButton.filled(
                        tooltip: 'Fill with AI',
                        icon: const Icon(Icons.arrow_upward),
                        onPressed: _runAi,
                      ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _paidBySection() {
    final members = _gs.members;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const SectionTitle('Paid by'),
            TextButton(
              onPressed: () => setState(() => _multiPayer = !_multiPayer),
              child: Text(_multiPayer ? 'Single payer' : 'Multiple payers'),
            ),
          ],
        ),
        if (!_multiPayer)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final m in members)
                ChoiceChip(
                  label: Text(m.id == _gs.me?.id ? 'You' : m.name),
                  selected: _payerId == m.id,
                  onSelected: (_) => setState(() => _payerId = m.id),
                ),
            ],
          )
        else ...[
          for (final m in members)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(child: Text(m.id == _gs.me?.id ? 'You' : m.name)),
                  SizedBox(
                    width: 130,
                    child: TextField(
                      controller: _payerCtrls[m.id],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textAlign: TextAlign.right,
                      decoration: const InputDecoration(
                        isDense: true,
                        prefixText: '₹ ',
                        hintText: '0',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _splitSection(SplitResult result) {
    final members = _gs.members;
    final suffix = {
      SplitType.exact: null,
      SplitType.percent: '%',
      SplitType.shares: 'sh',
      SplitType.equal: null,
    }[_type];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Split'),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<SplitType>(
            showSelectedIcon: false,
            segments: [
              for (final t in SplitType.values)
                ButtonSegment(value: t, label: Text(t.label)),
            ],
            selected: {_type},
            onSelectionChanged: (v) => setState(() => _type = v.first),
          ),
        ),
        const SizedBox(height: 8),
        for (final m in members)
          Row(
            children: [
              Checkbox(
                value: _selected.contains(m.id),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _selected.add(m.id);
                  } else {
                    _selected.remove(m.id);
                  }
                }),
              ),
              Expanded(child: Text(m.id == _gs.me?.id ? 'You' : m.name)),
              if (_type != SplitType.equal && _selected.contains(m.id))
                SizedBox(
                  width: 96,
                  child: TextField(
                    controller: _splitCtrls[m.id],
                    keyboardType: _type == SplitType.shares
                        ? TextInputType.number
                        : const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.right,
                    decoration: InputDecoration(
                      isDense: true,
                      prefixText: _type == SplitType.exact ? '₹ ' : null,
                      suffixText: suffix,
                      hintText: '0',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              SizedBox(
                width: 84,
                child: Text(
                  _selected.contains(m.id) && (result.amounts[m.id] ?? 0) > 0
                      ? Money.format(result.amounts[m.id]!)
                      : '—',
                  textAlign: TextAlign.right,
                ),
              ),
            ],
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            TextButton(
              onPressed: () => setState(() {
                _selected
                  ..clear()
                  ..addAll(members.map((m) => m.id));
              }),
              child: const Text('Select all'),
            ),
            TextButton(
              onPressed: () => setState(_selected.clear),
              child: const Text('None'),
            ),
          ],
        ),
      ],
    );
  }
}
