// Step-up: actions like approve and reject need a second factor
// verified in the last 15 minutes. The api says so with a 401 and
// `WWW-Authenticate: step-up`; the app then asks for a TOTP code,
// verifies it, and runs the action once more.
//
// TOTP only for now. Someone with no factor can add an authenticator
// here (add_authenticator.dart). A user whose only factor is a passkey
// or security key is sent to the console; device-key step-up comes with
// pairing.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'add_authenticator.dart';
import 'api/api_error.dart';
import 'session/auth.dart';
import 'theme/tokens.dart';
import 'widgets/widgets.dart';

class StepUpCancelled implements Exception {
  const StepUpCancelled();
}

/// Runs [action]. If the api asks for a fresh second factor, verifies
/// one and runs [action] again, once. Throws StepUpCancelled when the
/// user backs out.
Future<T> withStepUp<T>(BuildContext context, Future<T> Function() action) async {
  try {
    return await action();
  } on ApiError catch (e) {
    if (!e.stepUp || !context.mounted) rethrow;
    final verified = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _StepUpSheet(),
    );
    if (verified != true) throw const StepUpCancelled();
    return await action();
  }
}

class _Factor {
  const _Factor(this.id, this.kind, this.label);
  final String id;
  final String kind;
  final String label;
}

class _StepUpSheet extends ConsumerStatefulWidget {
  const _StepUpSheet();

  @override
  ConsumerState<_StepUpSheet> createState() => _StepUpSheetState();
}

class _StepUpSheetState extends ConsumerState<_StepUpSheet> {
  final _code = TextEditingController();
  List<_Factor>? _factors;
  _Factor? _factor;
  Object? _loadError;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadFactors();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _loadFactors() async {
    try {
      final rows = await ref.read(apiProvider).get('/api/v1/users/me/mfa/factors') as List;
      final factors = [
        for (final f in rows)
          if (f is Map<String, dynamic>)
            _Factor(f['id'] as String, (f['kind'] as String?) ?? '', (f['label'] as String?) ?? ''),
      ];
      setState(() {
        _factors = factors;
        _factor = factors.where((f) => f.kind == 'totp').firstOrNull;
      });
    } catch (e) {
      setState(() => _loadError = e);
    }
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Enter the 6-digit code.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = ref.read(apiProvider);
    try {
      // A challenge is single use, right or wrong, so every attempt
      // starts a new one.
      final ch = await api.post('/api/v1/auth/mfa/challenge', {'kind': 'totp'}) as Map<String, dynamic>;
      await api.post('/api/v1/auth/mfa/verify', {
        'challenge_id': ch['challenge_id'],
        'factor_id': _factor!.id,
        'code': code,
      });
      if (mounted) Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      setState(() {
        _error = switch (e.status) {
          400 || 410 => 'That code wasn\'t accepted. Wait for the next code and try again.',
          429 => 'Too many attempts. Wait a few minutes, then try again.',
          _ => e.display,
        };
      });
    } finally {
      _code.clear();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final factors = _factors;
    final totp = factors?.where((f) => f.kind == 'totp').toList() ?? const <_Factor>[];

    Widget body;
    if (_loadError != null) {
      body = ErrorBanner(_loadError!, title: 'Couldn\'t load your second factors.');
    } else if (factors == null) {
      body = const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (factors.isEmpty) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Notice(
            tone: Tone.warn,
            child: Text('You have no second factor yet. Add an authenticator app, then come back to this.'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () async {
              if (await addAuthenticator(context) && mounted) {
                setState(() => _factors = null);
                _loadFactors();
              }
            },
            child: const Text('Add an authenticator'),
          ),
        ],
      );
    } else if (totp.isEmpty) {
      body = const Notice(
        tone: Tone.info,
        child: Text(
          'Your second factor is a passkey or security key, which the app can\'t use yet. Approve this in the console.',
        ),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (totp.length > 1) ...[
            RadioGroup<String>(
              groupValue: _factor?.id,
              onChanged: (id) {
                if (!_busy) setState(() => _factor = totp.firstWhere((f) => f.id == id));
              },
              child: Column(
                children: [
                  for (final f in totp)
                    RadioListTile<String>(
                      value: f.id,
                      title: Text(f.label.isEmpty ? 'Authenticator app' : f.label),
                      contentPadding: EdgeInsets.zero,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
          TextField(
            controller: _code,
            enabled: !_busy,
            autofocus: true,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _verify(),
            style: t.titleLarge!.copyWith(fontFamily: Sb.mono, letterSpacing: 6),
            decoration: InputDecoration(labelText: '6-digit code', errorText: _error),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _verify, child: Text(_busy ? 'Checking…' : 'Verify')),
        ],
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Confirm it\'s you', style: t.titleLarge),
          const SizedBox(height: 6),
          Text('Enter the code from your authenticator app.', style: t.bodyMedium!.copyWith(color: context.sb.muted)),
          const SizedBox(height: 16),
          body,
          const SizedBox(height: 8),
          TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        ],
      ),
    );
  }
}
