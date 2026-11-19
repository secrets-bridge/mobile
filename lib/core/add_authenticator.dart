// Adding an authenticator app from the phone, so a vote never stops at
// "add one in the console". Same api as the console: enrol returns a
// key and an otpauth:// link; confirm takes the first code. The key is
// a credential: it is never logged or stored, and it is dropped when
// the sheet closes.
//
// Enrol and confirm are single-shot: a wrong code ends that key, so the
// entry it made in the authenticator app has to go and we start again.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api/api_error.dart';
import 'session/auth.dart';
import 'step_up.dart';
import 'theme/tokens.dart';
import 'widgets/widgets.dart';

/// Opens the add-authenticator sheet. True when a factor was added.
Future<bool> addAuthenticator(BuildContext context) async {
  final added = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _AddAuthenticatorSheet(),
  );
  if (added == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Authenticator added.')));
  }
  return added == true;
}

class _Enrolment {
  const _Enrolment(this.challengeId, this.secret, this.uri);
  final String challengeId;
  final String secret;
  final String uri;
}

class _AddAuthenticatorSheet extends ConsumerStatefulWidget {
  const _AddAuthenticatorSheet();

  @override
  ConsumerState<_AddAuthenticatorSheet> createState() => _AddAuthenticatorSheetState();
}

class _AddAuthenticatorSheetState extends ConsumerState<_AddAuthenticatorSheet> {
  final _code = TextEditingController();
  _Enrolment? _enrolment;
  Object? _startError;
  String? _error;
  bool _dead = false;
  bool _busy = false;
  bool _openFailed = false;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _enrolment = null;
    _code.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _enrolment = null;
      _startError = null;
      _error = null;
      _dead = false;
      _openFailed = false;
      _copied = false;
      _code.clear();
    });
    final api = ref.read(apiProvider);
    // Labels are unique per person, so the time keeps a second phone
    // entry from clashing with the first.
    final label = 'Phone ${DateFormat('d MMM HH:mm').format(DateTime.now())}';
    try {
      // Someone who already has a factor proves it before adding another.
      final res = await withStepUp(
        context,
        () async => await api.post('/api/v1/users/me/mfa/totp/enroll', {'label': label}) as Map<String, dynamic>,
      );
      if (!mounted) return;
      setState(() => _enrolment = _Enrolment(
            res['challenge_id'] as String,
            res['secret_base32'] as String,
            res['provisioning_uri'] as String,
          ));
    } on StepUpCancelled {
      if (mounted) Navigator.of(context).pop(false);
    } catch (e) {
      if (mounted) setState(() => _startError = e);
    }
  }

  Future<void> _open() async {
    final e = _enrolment;
    if (e == null) return;
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(e.uri), mode: LaunchMode.externalApplication);
    } catch (_) {
      ok = false;
    }
    if (!ok && mounted) setState(() => _openFailed = true);
  }

  Future<void> _confirm() async {
    final e = _enrolment;
    final code = _code.text.trim();
    if (e == null) return;
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Enter the 6-digit code.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(apiProvider).post('/api/v1/users/me/mfa/totp/confirm', {'challenge_id': e.challengeId, 'code': code});
      if (mounted) Navigator.of(context).pop(true);
    } on ApiError catch (err) {
      setState(() {
        if (err.status == 400 || err.status == 410) {
          _dead = true;
        } else {
          _error = err.rateLimited ? 'Too many attempts. Wait a few minutes, then try again.' : err.display;
        }
      });
    } finally {
      _code.clear();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.sb;
    final e = _enrolment;

    Widget body;
    if (_startError != null) {
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ErrorBanner(_startError!, title: 'Couldn\'t start adding an authenticator.'),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: _start, child: const Text('Try again')),
      ]);
    } else if (e == null) {
      body = const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
    } else if (_dead) {
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Notice(
          tone: Tone.bad,
          title: 'That code didn\'t match',
          child: Text(
            'This key can\'t be used any more. Remove the Secrets Bridge entry you just added in your '
            'authenticator app, then start again.',
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _start, child: const Text('Start again')),
      ]);
    } else {
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('1. Add Secrets Bridge to your authenticator app.', style: t.titleSmall),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: _busy ? null : _open, child: const Text('Open authenticator app')),
        if (_openFailed) ...[
          const SizedBox(height: 8),
          const Notice(
            tone: Tone.warn,
            child: Text('No authenticator app opened. Install one, or add this key to it by hand.'),
          ),
        ],
        const SizedBox(height: 12),
        Text('Or type this key into it:', style: t.bodySmall),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(
            child: SelectableText(
              groupKey(e.secret),
              style: t.bodyMedium!.copyWith(fontFamily: Sb.mono, color: c.ink, letterSpacing: 0.5),
            ),
          ),
          IconButton(
            tooltip: 'Copy key',
            icon: const Icon(Icons.copy_outlined),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: e.secret));
              if (mounted) setState(() => _copied = true);
            },
          ),
        ]),
        if (_copied) Text('Key copied.', style: t.bodySmall!.copyWith(color: c.accentInk)),
        const SizedBox(height: 16),
        Text('2. Enter the 6-digit code it shows.', style: t.titleSmall),
        const SizedBox(height: 8),
        TextField(
          controller: _code,
          enabled: !_busy,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _confirm(),
          style: t.titleLarge!.copyWith(fontFamily: Sb.mono, letterSpacing: 6),
          decoration: InputDecoration(labelText: '6-digit code', errorText: _error),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _confirm, child: Text(_busy ? 'Checking…' : 'Add authenticator')),
      ]);
    }

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Add an authenticator', style: t.titleLarge),
          const SizedBox(height: 4),
          Text('Approving and rejecting ask for a code from it.', style: t.bodySmall),
          const SizedBox(height: 16),
          body,
          const SizedBox(height: 8),
          TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        ],
      ),
    );
  }
}

/// "JBSWY3DPEHPK3PXP" -> "JBSW Y3DP EHPK 3PXP": easier to type.
@visibleForTesting
String groupKey(String s) => [for (var i = 0; i < s.length; i += 4) s.substring(i, i + 4 > s.length ? s.length : i + 4)].join(' ');
