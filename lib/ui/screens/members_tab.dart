import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/upi.dart';
import '../../models/member.dart';
import '../../repositories/group_repository.dart';
import '../../state/group_state.dart';
import '../common.dart';

class MembersTab extends StatelessWidget {
  const MembersTab({super.key});

  Future<void> _editMember(BuildContext context, {Member? existing}) async {
    final s = context.read<GroupState>();
    final repo = context.read<GroupRepository>();
    final name = TextEditingController(text: existing?.name ?? '');
    final email = TextEditingController(text: existing?.email ?? '');
    final phone = TextEditingController(text: existing?.phone ?? '');
    final upi = TextEditingController(text: existing?.upiId ?? '');
    String? error;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(existing == null ? 'Add a friend' : 'Edit member'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (existing == null)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                      'No account needed. They can claim this profile later with the invite code.',
                    ),
                  ),
                TextField(
                  controller: name,
                  autofocus: existing == null,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email (optional)',
                    helperText: 'Only this email can claim the guest',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone (optional)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: upi,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: 'UPI ID (optional)',
                    errorText: error,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isEmpty) return;
                if (upi.text.trim().isNotEmpty && !isValidUpiId(upi.text)) {
                  setLocal(() => error = 'Use the form name@bank');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    final n = name.text, e = email.text, p = phone.text, u = upi.text;
    name.dispose();
    email.dispose();
    phone.dispose();
    upi.dispose();
    if (ok != true) return;

    if (existing == null) {
      repo.addGuest(s.groupId, name: n, email: e, phone: p, upiId: u);
    } else {
      repo.updateMember(
        s.groupId,
        Member(id: existing.id, name: n, email: e, phone: p, upiId: u),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<GroupState>();
    final cs = Theme.of(context).colorScheme;
    final code = s.group?.inviteCode ?? '';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('Invite friends'),
                const Text('Friends with the app can join using this code:'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        code,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              letterSpacing: 4,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy',
                      icon: const Icon(Icons.copy),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: code));
                        showSnack(context, 'Code copied');
                      },
                    ),
                    IconButton(
                      tooltip: 'Share',
                      icon: const Icon(Icons.share),
                      onPressed: () => Share.share(
                        'Join "${s.group?.name}" on Hisab-Kitab! Open the app → Join with code → $code',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const SectionTitle('Members'),
            TextButton.icon(
              onPressed: s.archived ? null : () => _editMember(context),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Add friend'),
            ),
          ],
        ),
        for (final m in s.members)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(child: Text(initials(m.name))),
            title: Text(m.id == s.me?.id ? '${m.name} (you)' : m.name),
            subtitle: Text(
              [
                m.isClaimed ? 'Has the app' : 'Guest — not on the app yet',
                if ((m.upiId ?? '').isNotEmpty) 'UPI: ${m.upiId}',
              ].join(' · '),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (m.pending) const PendingBadge(),
                if (!m.isClaimed) Icon(Icons.person_outline, color: cs.outline),
                const Icon(Icons.edit_outlined, size: 18),
              ],
            ),
            onTap: () => _editMember(context, existing: m),
          ),
      ],
    );
  }
}
