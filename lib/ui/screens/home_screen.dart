import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/group.dart';
import '../../repositories/group_repository.dart';
import '../../state/session_controller.dart';
import '../common.dart';
import 'group_screen.dart';
import 'join_group_screen.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final Stream<List<Group>> _groups;

  @override
  void initState() {
    super.initState();
    final uid = context.read<SessionController>().me!.uid;
    _groups = context.read<GroupRepository>().watchGroups(uid);
  }

  Future<void> _createGroup() async {
    final nameCtrl = TextEditingController();
    String emoji = '✈️';
    const emojis = [
      '✈️',
      '🏖️',
      '🏔️',
      '🍕',
      '🏠',
      '🎉',
      '🚗',
      '🛒',
      '🎬',
      '👥',
    ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('New group'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Group name (e.g. Goa trip)',
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                children: [
                  for (final e in emojis)
                    ChoiceChip(
                      label: Text(e, style: const TextStyle(fontSize: 18)),
                      selected: emoji == e,
                      onSelected: (_) => setLocal(() => emoji = e),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    final name = nameCtrl.text.trim();
    nameCtrl.dispose();
    if (ok != true || name.isEmpty || !mounted) return;
    final me = context.read<SessionController>().me!;
    final id = context.read<GroupRepository>().createGroup(
      name: name,
      emoji: emoji,
      me: me,
    );
    _open(id);
  }

  void _open(String groupId) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => GroupScreen(groupId: groupId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hisab-Kitab'),
        actions: [
          IconButton(
            tooltip: 'Join with code',
            icon: const Icon(Icons.group_add_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const JoinGroupScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Profile',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ProfileScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createGroup,
        icon: const Icon(Icons.add),
        label: const Text('New group'),
      ),
      body: StreamBuilder<List<Group>>(
        stream: _groups,
        builder: (context, snap) {
          if (snap.hasError) {
            return EmptyNote('Could not load groups.\n${snap.error}');
          }
          if (!snap.hasData)
            return const Center(child: CircularProgressIndicator());
          final groups = snap.data!;
          if (groups.isEmpty) {
            return const EmptyNote(
              'No groups yet.\nCreate one for your next trip, or join a friend\'s with a code.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            itemCount: groups.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final g = groups[i];
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(g.emoji, style: const TextStyle(fontSize: 20)),
                  ),
                  title: Text(g.name),
                  subtitle: Text(
                    '${g.memberUids.length} member${g.memberUids.length == 1 ? '' : 's'}${g.archived ? ' · Archived' : ''}',
                  ),
                  trailing: g.pending
                      ? const PendingBadge()
                      : const Icon(Icons.chevron_right),
                  onTap: () => _open(g.id),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
