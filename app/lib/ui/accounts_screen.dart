import 'package:material_ui/material_ui.dart';

import '../app/env.dart';
import '../app/theme.dart';
import '../l10n/strings.dart';
import '../platform/bridge.dart';

/// Settings → "Connected accounts": one site per row, connected or not.
/// `full` flavor only (see `hasAccounts`).
class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  List<SiteAccount>? _accounts;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final accounts = await bridge.accounts();
    if (mounted) setState(() => _accounts = accounts);
  }

  Future<void> _signIn(SiteAccount account) async {
    await bridge.accountLogin(account.id);
    await _load();
  }

  Future<void> _signOut(SiteAccount account) async {
    await bridge.accountLogout(account.id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr.connectedAccounts)),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Text(
              tr.accountsIntro,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          for (final account in _accounts ?? const <SiteAccount>[])
            ListTile(
              leading: Icon(
                account.connected ? Icons.check_circle : Icons.account_circle_outlined,
                color: account.connected ? amber : null,
              ),
              title: Text(account.name),
              subtitle: Text(account.connected ? tr.connected : tr.notConnected),
              trailing: account.connected
                  ? TextButton(onPressed: () => _signOut(account), child: Text(tr.signOut))
                  : FilledButton(
                      onPressed: () => _signIn(account),
                      style: FilledButton.styleFrom(backgroundColor: amber, foregroundColor: onAmber),
                      child: Text(tr.signIn),
                    ),
            ),
        ],
      ),
    );
  }
}
