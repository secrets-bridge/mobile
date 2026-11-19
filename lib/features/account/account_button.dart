// The signed-in user, behind a button in the top bar: who you are,
// which control plane, adding an authenticator, and sign out.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/add_authenticator.dart';
import '../../core/session/auth.dart';
import '../../core/theme/tokens.dart';

class AccountButton extends ConsumerWidget {
  const AccountButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (auth is! AuthSignedIn) return const SizedBox.shrink();
    final c = context.sb;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: IconButton(
        tooltip: 'Account',
        onPressed: () => showModalBottomSheet<void>(context: context, builder: (_) => const _AccountSheet()),
        icon: Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.accentSoft,
            border: Border.all(color: c.accentLine),
            borderRadius: BorderRadius.circular(Sb.radius),
          ),
          child: Text(
            initials(auth.me.name),
            style: Theme.of(context).textTheme.labelMedium!.copyWith(color: c.accentInk),
          ),
        ),
      ),
    );
  }
}

/// Up to two initials from a name or an email.
String initials(String name) {
  final parts = name.split('@').first.split(RegExp(r'[\s._-]+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  return (parts.length == 1 ? parts.first.substring(0, 1) : parts.first[0] + parts.last[0]).toUpperCase();
}

class _AccountSheet extends ConsumerWidget {
  const _AccountSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (auth is! AuthSignedIn) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final c = context.sb;
    final host = Uri.tryParse(auth.serverUrl)?.host ?? auth.serverUrl;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Sb.pad, 20, Sb.pad, Sb.pad),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(auth.me.name, style: t.titleMedium),
            if (auth.me.displayName.isNotEmpty) Text(auth.me.email, style: t.bodySmall),
            const SizedBox(height: 4),
            Text(
              host,
              style: t.bodySmall!.copyWith(fontFamily: Sb.mono, color: c.muted),
            ),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: () {
                final nav = Navigator.of(context);
                final outer = nav.context;
                nav.pop();
                addAuthenticator(outer);
              },
              child: const Text('Add an authenticator'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                Navigator.pop(context);
                ref.read(authProvider.notifier).signOut();
              },
              child: const Text('Sign out'),
            ),
          ],
        ),
      ),
    );
  }
}
