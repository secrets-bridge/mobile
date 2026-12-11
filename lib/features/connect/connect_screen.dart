// First launch: which control plane to talk to.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_client.dart';
import '../../core/session/auth.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/widgets.dart';

class ConnectScreen extends ConsumerStatefulWidget {
  const ConnectScreen({super.key});

  @override
  ConsumerState<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends ConsumerState<ConnectScreen> {
  final _url = TextEditingController();
  String? _fieldError;
  Object? _error;
  bool _busy = false;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final n = normalizeServerUrl(_url.text);
    setState(() {
      _fieldError = n.error;
      _error = null;
    });
    if (n.url == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(authProvider.notifier).connect(n.url!);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 32),
            Text('Secrets Bridge', style: t.labelMedium!.copyWith(color: context.sb.accentInk, letterSpacing: 0.4)),
            const SizedBox(height: 8),
            Text('Sign in from the console', style: t.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'In the Secrets Bridge console, open Second factor, then Link a phone, and scan the code.',
              style: t.bodyMedium!.copyWith(color: context.sb.muted),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _busy ? null : () => (context.canPop() ? context.pop() : context.go('/link')),
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Scan to sign in'),
            ),
            const SizedBox(height: 32),
            Text('Or sign in with a password', style: t.titleSmall),
            const SizedBox(height: 4),
            Text(
              'Use the address you open the console at. The app talks only to that control plane.',
              style: t.bodySmall!.copyWith(color: context.sb.muted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _url,
              enabled: !_busy,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _connect(),
              decoration: InputDecoration(
                labelText: 'Control plane address',
                hintText: 'secrets-bridge.example.com',
                errorText: _fieldError,
              ),
            ),
            if (_error != null) ...[const SizedBox(height: 12), ErrorBanner(_error!, title: 'Not connected.')],
            const SizedBox(height: 20),
            OutlinedButton(onPressed: _busy ? null : _connect, child: Text(_busy ? 'Connecting…' : 'Connect')),
          ],
        ),
      ),
    );
  }
}
