// Sign in: scan a code from the console (api#353), or a local account
// with email and password.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_error.dart';
import '../../core/session/auth.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/widgets.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  Object? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).signIn(_email.text.trim(), _password.text);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      // The password never outlives the attempt.
      _password.clear();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final t = Theme.of(context).textTheme;
    final server = auth is AuthSignedOut ? Uri.parse(auth.serverUrl).host : '';
    final notice = auth is AuthSignedOut ? auth.notice : null;
    final err = _error;

    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 32),
              Text('Secrets Bridge', style: t.labelMedium!.copyWith(color: context.sb.accentInk, letterSpacing: 0.4)),
              const SizedBox(height: 8),
              Text('Sign in', style: t.headlineSmall),
              const SizedBox(height: 6),
              Row(
                children: [
                  Flexible(
                    child: Text(server, style: t.bodyMedium!.copyWith(color: context.sb.muted)),
                  ),
                  TextButton(
                    onPressed: _busy ? null : () => ref.read(authProvider.notifier).forgetServer(),
                    child: const Text('Change'),
                  ),
                ],
              ),
              if (notice != null) ...[const SizedBox(height: 8), Notice(tone: Tone.info, child: Text(notice))],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _busy ? null : () => (context.canPop() ? context.pop() : context.go('/link')),
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Scan to sign in'),
              ),
              const SizedBox(height: 28),
              Text('Or with a password', style: t.titleSmall),
              const SizedBox(height: 8),
              TextFormField(
                controller: _email,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                autofillHints: const [AutofillHints.username, AutofillHints.email],
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Email'),
                validator: (v) => (v ?? '').trim().contains('@') ? null : 'Enter your email address.',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                enabled: !_busy,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.go,
                onFieldSubmitted: (_) => _signIn(),
                decoration: const InputDecoration(labelText: 'Password'),
                validator: (v) => (v ?? '').isEmpty ? 'Enter your password.' : null,
              ),
              if (err != null) ...[
                const SizedBox(height: 12),
                ErrorBanner(
                  err,
                  title: err is ApiError && err.status == 401 ? 'Wrong email or password.' : 'Not signed in.',
                ),
              ],
              const SizedBox(height: 20),
              OutlinedButton(onPressed: _busy ? null : _signIn, child: Text(_busy ? 'Signing in…' : 'Sign in')),
            ],
          ),
        ),
      ),
    );
  }
}
