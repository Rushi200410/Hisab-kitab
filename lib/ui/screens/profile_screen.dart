import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_config.dart';
import '../../services/account_service.dart';

import '../../core/upi.dart';
import '../../repositories/auth_repository.dart';
import '../../repositories/user_repository.dart';
import '../../state/session_controller.dart';
import '../common.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _upi;

  @override
  void initState() {
    super.initState();
    final me = context.read<SessionController>().me!;
    _name = TextEditingController(text: me.name);
    _phone = TextEditingController(text: me.phone ?? '');
    _upi = TextEditingController(text: me.upiId ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _upi.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final me = context.read<SessionController>().me!;
    await context.read<UserRepository>().updateProfile(
      uid: me.uid,
      name: _name.text,
      phone: _phone.text,
      upiId: _upi.text,
    );
    if (mounted) {
      showSnack(context, 'Profile saved');
      Navigator.pop(context);
    }
  }

  Future<void> _deleteAccount() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
          'This permanently deletes your login and profile. Your name stays in shared '
          'groups as a guest so everyone else\'s balances remain correct. '
          'This can\'t be undone and needs an internet connection.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final nav = Navigator.of(context);
    final auth = context.read<AuthRepository>();
    final account = context.read<AccountService>();
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      await account.deleteAccount();
      await auth.signOut();
      nav.popUntil((r) => r.isFirst);
    } on AccountException catch (e) {
      nav.pop(); // close the progress dialog
      if (mounted) showSnack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<SessionController>().me!;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: CircleAvatar(
                radius: 36,
                child: Text(
                  initials(me.name),
                  style: const TextStyle(fontSize: 24),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(child: Text(me.email)),
            const SizedBox(height: 24),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Name'),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Enter your name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone (optional)',
                helperText:
                    'Helps friends who added you as a guest to match you',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _upi,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'UPI ID (optional)',
                hintText: 'name@bank',
                helperText:
                    'Friends can pay you in one tap from the settle-up screen',
              ),
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.isEmpty) return null;
                return isValidUpiId(t)
                    ? null
                    : 'That doesn\'t look like a UPI ID (name@bank)';
              },
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _save, child: const Text('Save')),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              icon: const Icon(Icons.logout),
              label: const Text('Sign out'),
              onPressed: () async {
                final nav = Navigator.of(context);
                await context.read<AuthRepository>().signOut();
                nav.popUntil((r) => r.isFirst);
              },
            ),
            const SizedBox(height: 32),
            const Divider(),
            if (AppConfig.privacyPolicyUrl.isNotEmpty)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Privacy policy'),
                onTap: () => launchUrl(
                  Uri.parse(AppConfig.privacyPolicyUrl),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                Icons.delete_forever_outlined,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                'Delete account',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              onTap: _deleteAccount,
            ),
          ],
        ),
      ),
    );
  }
}
