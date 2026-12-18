import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/invite_service.dart';
import '../common.dart';
import 'group_screen.dart';

class JoinGroupScreen extends StatefulWidget {
  const JoinGroupScreen({super.key});

  @override
  State<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends State<JoinGroupScreen> {
  final _code = TextEditingController();
  InvitePreview? _preview;
  String? _claimId; // null => join as a new member
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final p = await context.read<InviteService>().preview(_code.text);
      if (mounted) setState(() => _preview = p);
    } on InviteException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await context.read<InviteService>().join(
        _code.text,
        claimMemberId: _claimId,
      );
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => GroupScreen(groupId: id)),
      );
    } on InviteException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    return Scaffold(
      appBar: AppBar(title: const Text('Join a group')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Invite code',
              hintText: 'e.g. K7P3XQ9M',
            ),
            onChanged: (_) {
              if (_preview != null) setState(() => _preview = null);
            },
          ),
          const SizedBox(height: 12),
          if (p == null)
            FilledButton(
              onPressed: _busy || _code.text.trim().length < 6 ? null : _lookup,
              child: _busy
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Find group'),
            ),
          if (p != null) ...[
            Card(
              child: ListTile(
                leading: CircleAvatar(child: Text(p.emoji)),
                title: Text(p.name),
                subtitle: Text(
                  '${p.memberCount} member${p.memberCount == 1 ? '' : 's'}',
                ),
              ),
            ),
            const SizedBox(height: 12),
            const SectionTitle('Who are you in this group?'),
            if (p.guests.isNotEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'If a friend already added you by name, pick yourself to take over that '
                  'profile and keep all your past expenses.',
                ),
              ),
            RadioListTile<String?>(
              value: null,
              groupValue: _claimId,
              title: const Text('I\'m new — add me as a member'),
              onChanged: (v) => setState(() => _claimId = v),
            ),
            for (final g in p.guests)
              RadioListTile<String?>(
                value: g.id,
                groupValue: _claimId,
                title: Text('I\'m ${g.name}'),
                onChanged: (v) => setState(() => _claimId = v),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _join,
              child: _busy
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Join group'),
            ),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }
}
