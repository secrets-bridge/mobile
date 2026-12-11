// Scan to sign in (api#353). The console shows a QR code holding the
// server address and a one-time code. The app claims the code, shows a
// 4-digit match code, and waits while the person checks the console
// shows the same digits and links the phone. Then it collects its own
// session. No email or password on the phone.

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_error.dart';
import '../../core/session/auth.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/widgets.dart';

/// What a scanned QR code carries.
class LinkCode {
  const LinkCode(this.server, this.code);
  final String server;
  final String code;

  /// Parses `secretsbridge://link?server=...&code=...`. Null for any
  /// other QR code, so the scanner keeps looking.
  static LinkCode? parse(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != 'secretsbridge' || uri.host != 'link') return null;
    final server = uri.queryParameters['server'];
    final code = uri.queryParameters['code'];
    if (server == null || code == null || server.isEmpty || code.isEmpty) return null;
    return LinkCode(server, code);
  }
}

class LinkScreen extends ConsumerStatefulWidget {
  const LinkScreen({super.key});

  @override
  ConsumerState<LinkScreen> createState() => _LinkScreenState();
}

enum _Stage { start, scan, type, waiting, failed }

class _LinkScreenState extends ConsumerState<LinkScreen> {
  // The camera only turns on when the person chooses to scan.
  _Stage _stage = _Stage.start;
  final _server = TextEditingController();
  final _code = TextEditingController();
  final _scanner = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  String? _matchCode;
  String? _failure;
  String? _fieldError;
  bool _busy = false;
  Timer? _poll;
  bool _handled = false;

  @override
  void initState() {
    super.initState();
    final auth = ref.read(authProvider);
    if (auth is AuthSignedOut) _server.text = Uri.parse(auth.serverUrl).host;
  }

  @override
  void dispose() {
    _poll?.cancel();
    _scanner.dispose();
    _server.dispose();
    _code.dispose();
    super.dispose();
  }

  String get _deviceName => Platform.isIOS ? 'iPhone' : 'Android phone';
  String get _platform => Platform.isIOS ? 'ios' : 'android';

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final b in capture.barcodes) {
      final link = b.rawValue == null ? null : LinkCode.parse(b.rawValue!);
      if (link != null) {
        _handled = true;
        unawaited(_scanner.stop().catchError((Object _) {}));
        unawaited(_claim(link.server, link.code));
        return;
      }
    }
  }

  Future<void> _claimTyped() async {
    final n = normalizeServerUrl(_server.text);
    if (n.url == null) {
      setState(() => _fieldError = n.error);
      return;
    }
    await _claim(n.url!, _code.text);
  }

  Future<void> _claim(String rawServer, String code) async {
    final n = normalizeServerUrl(rawServer);
    if (n.url == null) {
      _fail(n.error ?? 'That code points at an address the app can\'t use.');
      return;
    }
    final url = n.url!;
    setState(() {
      _busy = true;
      _fieldError = null;
    });
    try {
      final api = ApiClient(serverUrl: url, session: () async => null);
      final c = await api.claimDevice(code, _deviceName, _platform);
      if (!mounted) return;
      setState(() {
        _matchCode = c.matchCode;
        _stage = _Stage.waiting;
      });
      _poll = Timer.periodic(const Duration(seconds: 2), (_) => _collect(api, url, c.pairingId, c.pollToken));
    } on ApiError catch (e) {
      _fail(e.status == 404 ? 'That code has expired or was already used. Start again on the console.' : e.display);
    } catch (e) {
      _fail(e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _collecting = false;

  Future<void> _collect(ApiClient api, String url, String id, String token) async {
    if (_collecting) return;
    _collecting = true;
    try {
      final session = await api.collectDevice(id, token);
      if (session == null) return;
      _poll?.cancel();
      await ref.read(authProvider.notifier).signInLinked(url, session);
    } on ApiError catch (e) {
      _poll?.cancel();
      _fail(
        e.status == 404
            ? 'The link wasn\'t confirmed in time, or it was cancelled. Start again on the console.'
            : e.display,
      );
    } finally {
      _collecting = false;
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _failure = message;
      _stage = _Stage.failed;
      _busy = false;
    });
  }

  void _restart() {
    _poll?.cancel();
    setState(() {
      _handled = false;
      _matchCode = null;
      _failure = null;
      _stage = _Stage.scan;
    });
    // The scanner may already be running again; a second start is harmless.
    unawaited(_scanner.start().catchError((Object _) {}));
  }

  void _openCamera() {
    setState(() {
      _handled = false;
      _stage = _Stage.scan;
    });
    unawaited(_scanner.start().catchError((Object _) {}));
  }

  void _toStart() {
    _poll?.cancel();
    unawaited(_scanner.stop().catchError((Object _) {}));
    setState(() {
      _handled = false;
      _matchCode = null;
      _failure = null;
      _fieldError = null;
      _stage = _Stage.start;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_stage == _Stage.start ? 'Sign in' : 'Scan to sign in'),
        automaticallyImplyLeading: false,
        // This is the first screen, so there is often nothing to pop. The
        // camera, typing and a failed attempt all go back to the start.
        leading: const {_Stage.scan, _Stage.type, _Stage.failed}.contains(_stage)
            ? IconButton(icon: const Icon(Icons.arrow_back), tooltip: 'Back', onPressed: _toStart)
            : context.canPop()
            ? IconButton(icon: const Icon(Icons.close), tooltip: 'Cancel', onPressed: () => context.pop())
            : null,
      ),
      body: SafeArea(
        child: switch (_stage) {
          _Stage.start => _start(t),
          _Stage.scan => _scan(t),
          _Stage.type => _type(t),
          _Stage.waiting => _waiting(t),
          _Stage.failed => _failed(t),
        },
      ),
    );
  }

  void _passwordSignIn() {
    final auth = ref.read(authProvider);
    context.push(auth is AuthSignedOut ? '/login' : '/connect');
  }

  Widget _start(TextTheme t) {
    final auth = ref.watch(authProvider);
    final notice = auth is AuthSignedOut ? auth.notice : null;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 16),
        Text('Secrets Bridge', style: t.labelMedium!.copyWith(color: context.sb.accentInk, letterSpacing: 0.4)),
        const SizedBox(height: 8),
        Text('Sign in from the console', style: t.headlineSmall),
        const SizedBox(height: 8),
        Text(
          'On your computer, open the Secrets Bridge console, go to Second factor, then Link a phone. '
          'It shows a QR code for this phone to scan.',
          style: t.bodyMedium!.copyWith(color: context.sb.muted),
        ),
        if (notice != null) ...[const SizedBox(height: 16), Notice(tone: Tone.info, child: Text(notice))],
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _openCamera,
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Scan QR code'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => setState(() => _stage = _Stage.type),
          child: const Text('Type the code instead'),
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: _passwordSignIn, child: const Text('Sign in with a password')),
      ],
    );
  }

  Widget _scan(TextTheme t) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Point the camera at the QR code in the console.', style: t.bodyMedium!.copyWith(color: context.sb.muted)),
        const SizedBox(height: 16),
        AspectRatio(
          aspectRatio: 1,
          child: ClipRect(
            child: _busy
                ? const Center(child: CircularProgressIndicator())
                : MobileScanner(
                    controller: _scanner,
                    onDetect: _onDetect,
                    errorBuilder: (context, error) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          error.errorCode == MobileScannerErrorCode.permissionDenied
                              ? 'The app can\'t use the camera. Allow it in Settings, or type the code instead.'
                              : 'The camera didn\'t start. Type the code instead.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: () {
            unawaited(_scanner.stop().catchError((Object _) {}));
            setState(() => _stage = _Stage.type);
          },
          child: const Text('Type the code instead'),
        ),
      ],
    );
  }

  Widget _type(TextTheme t) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Text(
        'Under the QR code, choose "Can\'t scan?" to see the server and the code.',
        style: t.bodyMedium!.copyWith(color: context.sb.muted),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _server,
        enabled: !_busy,
        keyboardType: TextInputType.url,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(labelText: 'Server', errorText: _fieldError),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _code,
        enabled: !_busy,
        autocorrect: false,
        enableSuggestions: false,
        textCapitalization: TextCapitalization.characters,
        decoration: const InputDecoration(labelText: 'Code', hintText: 'XXXX-XXXX'),
        onSubmitted: (_) => _claimTyped(),
      ),
      const SizedBox(height: 20),
      FilledButton(onPressed: _busy ? null : _claimTyped, child: Text(_busy ? 'Checking…' : 'Continue')),
    ],
  );

  Widget _waiting(TextTheme t) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Text('Check the console', style: t.headlineSmall),
      const SizedBox(height: 8),
      Text(
        'The console should show the same number. If it does, choose Link this phone there.',
        style: t.bodyMedium!.copyWith(color: context.sb.muted),
      ),
      const SizedBox(height: 24),
      Center(
        child: Text(
          _matchCode ?? '',
          style: t.displayMedium!.copyWith(fontFamily: Sb.mono, letterSpacing: 12),
          semanticsLabel: 'Match code ${(_matchCode ?? '').split('').join(' ')}',
        ),
      ),
      const SizedBox(height: 24),
      const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))),
      const SizedBox(height: 8),
      Center(child: Text('Waiting for the console…', style: t.bodySmall)),
    ],
  );

  Widget _failed(TextTheme t) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Notice(tone: Tone.bad, child: Text(_failure ?? 'Not linked.')),
      const SizedBox(height: 20),
      FilledButton(onPressed: _restart, child: const Text('Scan again')),
    ],
  );
}
