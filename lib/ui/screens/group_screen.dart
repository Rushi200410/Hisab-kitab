import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../repositories/group_repository.dart';
import '../../services/export_service.dart';
import '../../state/group_state.dart';
import '../../state/session_controller.dart';
import '../common.dart';
import 'activity_tab.dart';
import 'add_expense_screen.dart';
import 'members_tab.dart';
import 'summary_tab.dart';

/// Pushes [child] with the SAME live GroupState as the current screen.
void pushWithGroupState(BuildContext context, Widget child) {
  final s = context.read<GroupState>();
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) =>
          ChangeNotifierProvider<GroupState>.value(value: s, child: child),
    ),
  );
}

class GroupScreen extends StatelessWidget {
  const GroupScreen({super.key, required this.groupId});
  final String groupId;

  @override
  Widget build(BuildContext context) {
    final me = context.read<SessionController>().me!;
    return ChangeNotifierProvider<GroupState>(
      create: (ctx) =>
          GroupState(ctx.read<GroupRepository>(), groupId, me.uid, me.name)
            ..start(),
      child: const _GroupView(),
    );
  }
}

class _GroupView extends StatelessWidget {
  const _GroupView();

  Future<void> _export(BuildContext context, String kind) async {
    final s = context.read<GroupState>();
    final svc = context.read<ExportService>();
    if (s.expenses.isEmpty) {
      showSnack(context, 'Add an expense first.');
      return;
    }
    try {
      final data = s.toReport();
      if (kind == 'pdf') {
        await svc.sharePdf(data);
      } else {
        await svc.shareCsv(data);
      }
    } catch (e) {
      if (context.mounted) showSnack(context, 'Export failed: $e');
    }
  }

  Future<void> _toggleArchive(BuildContext context, bool archive) async {
    final s = context.read<GroupState>();
    final repo = context.read<GroupRepository>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(archive ? 'Archive this group?' : 'Unarchive this group?'),
        content: Text(
          archive
              ? 'Archived groups become read-only: no new expenses, payments or members. '
                    'All balances and history are kept, and you can unarchive any time.'
              : 'The group will accept new expenses and payments again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(archive ? 'Archive' : 'Unarchive'),
          ),
        ],
      ),
    );
    if (ok == true) repo.setGroupArchived(s.groupId, archive);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<GroupState>();

    if (s.error != null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyNote('Could not open this group.\n${s.error}'),
      );
    }
    if (!s.loaded) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (s.group == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyNote('This group no longer exists.'),
      );
    }

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text('${s.group!.emoji} ${s.group!.name}'),
          actions: [
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: const Icon(Icons.more_vert),
              onSelected: (v) => v == 'archive' || v == 'unarchive'
                  ? _toggleArchive(context, v == 'archive')
                  : _export(context, v),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'pdf',
                  child: ListTile(
                    leading: Icon(Icons.picture_as_pdf),
                    title: Text('Share PDF report'),
                  ),
                ),
                PopupMenuItem(
                  value: 'csv',
                  child: ListTile(
                    leading: Icon(Icons.table_chart),
                    title: Text('Share CSV'),
                  ),
                ),
                if (s.iAmCreator)
                  PopupMenuItem(
                    value: s.archived ? 'unarchive' : 'archive',
                    child: ListTile(
                      leading: Icon(
                        s.archived ? Icons.unarchive : Icons.archive_outlined,
                      ),
                      title: Text(
                        s.archived ? 'Unarchive group' : 'Archive group',
                      ),
                    ),
                  ),
              ],
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Summary'),
              Tab(text: 'Activity'),
              Tab(text: 'Members'),
            ],
          ),
        ),
        floatingActionButton: s.archived
            ? null
            : FloatingActionButton.extended(
                onPressed: () =>
                    pushWithGroupState(context, const AddExpenseScreen()),
                icon: const Icon(Icons.add),
                label: const Text('Add expense'),
              ),
        body: Column(
          children: [
            if (s.archived)
              Material(
                color: Theme.of(context).colorScheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.archive_outlined,
                        size: 16,
                        color: Theme.of(context)
                            .colorScheme
                            .onSecondaryContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Archived: read-only',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSecondaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (s.hasPending)
              Material(
                color: Theme.of(context).colorScheme.tertiaryContainer,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.cloud_off,
                        size: 16,
                        color: Theme.of(context)
                            .colorScheme
                            .onTertiaryContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Saved on this device — will sync when you\'re online',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onTertiaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const Expanded(
              child: TabBarView(
                children: [SummaryTab(), ActivityTab(), MembersTab()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
