// Account, control plane and sign out.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session/auth.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/widgets.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (auth is! AuthSignedIn) return const SizedBox.shrink();
    final me = auth.me;
    final t = Theme.of(context).textTheme;

    Widget row(String label, Widget value) => ListTile(
      title: Text(label, style: t.bodySmall),
      subtitle: DefaultTextStyle(style: t.bodyMedium!, child: value),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          const SectionLabel('Account'),
          row('Name', Text(me.name)),
          row('Email', Text(me.email)),
          row(
            'Second factor',
            Text(
              me.mfaEnrolled
                  ? 'Enrolled. Approvals ask for a code.'
                  : 'None enrolled. Add one in the console before approving.',
            ),
          ),
          const SectionLabel('Control plane'),
          row('Address', Mono(auth.serverUrl)),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(Sb.pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton(
                  onPressed: () => ref.read(authProvider.notifier).signOut(),
                  child: const Text('Sign out'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => ref.read(authProvider.notifier).forgetServer(),
                  child: const Text('Use another control plane'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
