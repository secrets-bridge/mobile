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
import '../../core/widgets/logo.dart';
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

enum _Stage { start, scan, waiting, failed }

class _LinkScreenState extends ConsumerState<LinkScreen> {
  // The camera only turns on when the person chooses to scan.
  _Stage _stage = _Stage.start;
  final _scanner = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  String? _matchCode;
  String? _failure;
  bool _busy = false;
  Timer? _poll;
  bool _handled = false;

  @override
  void dispose() {
    _poll?.cancel();
    _scanner.dispose();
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

  Future<void> _claim(String rawServer, String code) async {
    final n = normalizeServerUrl(rawServer);
    if (n.url == null) {
      _fail(n.error ?? 'That code points at an address the app can\'t use.');
      return;
    }
    final url = n.url!;
    setState(() => _busy = true);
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
      _stage = _Stage.start;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final canPop = GoRouter.maybeOf(context)?.canPop() ?? false;
    return Scaffold(
      // The start screen carries its own header (the logo).
      appBar: _stage == _Stage.start && !canPop
          ? null
          : AppBar(
              title: Text(_stage == _Stage.start ? 'Sign in' : 'Scan to sign in'),
              automaticallyImplyLeading: false,
              // This is the first screen, so there is often nothing to pop. The
              // camera, typing and a failed attempt all go back to the start.
              leading: const {_Stage.scan, _Stage.failed}.contains(_stage)
                  ? IconButton(icon: const Icon(Icons.arrow_back), tooltip: 'Back', onPressed: _toStart)
                  : canPop
                  ? IconButton(icon: const Icon(Icons.close), tooltip: 'Cancel', onPressed: () => context.pop())
                  : null,
            ),
      body: SafeArea(
        child: switch (_stage) {
          _Stage.start => _start(t),
          _Stage.scan => _scan(t),
          _Stage.waiting => _waiting(t),
          _Stage.failed => _failed(t),
        },
      ),
    );
  }

  Widget _start(TextTheme t) {
    final auth = ref.watch(authProvider);
    final notice = auth is AuthSignedOut ? auth.notice : null;
    final c = context.sb;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
            children: [
              const Align(alignment: Alignment.centerLeft, child: Lockup()),
              const SizedBox(height: 36),
              const Center(child: _ScanArt()),
              const SizedBox(height: 28),
              Text('Approve from your phone', style: t.headlineSmall),
              const SizedBox(height: 8),
              Text(
                'Requests that wait on your vote come to this app. Secret values never do: '
                'there is nothing to reveal or copy here.',
                style: t.bodyMedium!.copyWith(color: c.muted, height: 1.45),
              ),
              if (notice != null) ...[const SizedBox(height: 16), Notice(tone: Tone.info, child: Text(notice))],
              const SizedBox(height: 24),
              Text('To sign in', style: t.labelLarge!.copyWith(color: c.muted)),
              const SizedBox(height: 8),
              const _Steps([
                (
                  'Open your profile in the console',
                  'On your computer: your name at the bottom of the sidebar, then Security.',
                ),
                ('Click Link a phone', 'Under Linked phones. A QR code appears; it lasts 2 minutes.'),
                ('Scan it, then match the digits', 'Both screens show the same 4 digits. Confirm on the computer.'),
              ]),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: c.rule)),
          ),
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                onPressed: _openCamera,
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Scan QR code'),
              ),
              const SizedBox(height: 8),
              Text(
                'The camera is used only to read the code.',
                textAlign: TextAlign.center,
                style: t.bodySmall!.copyWith(color: c.muted),
              ),
            ],
          ),
        ),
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
                              ? 'The app can\'t use the camera. Allow camera access for Secrets Bridge in Settings, then try again.'
                              : 'The camera didn\'t start. Go back and try again.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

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

/// A phone frame around a QR code, in the accent: what the button does.
class _ScanArt extends StatelessWidget {
  const _ScanArt();

  @override
  Widget build(BuildContext context) {
    final c = context.sb;
    return Container(
      width: 132,
      height: 132,
      decoration: BoxDecoration(
        color: c.accentSoft,
        border: Border.all(color: c.accentLine),
        borderRadius: BorderRadius.circular(Sb.radius * 3),
      ),
      alignment: Alignment.center,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(size: const Size.square(92), painter: _Corners(c.accentInk)),
          Icon(Icons.qr_code_2, size: 64, color: c.accentInk),
        ],
      ),
    );
  }
}

/// Four viewfinder corners.
class _Corners extends CustomPainter {
  _Corners(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    const l = 18.0;
    final w = size.width, h = size.height;
    for (final (x, y, dx, dy) in [(0.0, 0.0, 1.0, 1.0), (w, 0.0, -1.0, 1.0), (0.0, h, 1.0, -1.0), (w, h, -1.0, -1.0)]) {
      canvas.drawLine(Offset(x, y), Offset(x + dx * l, y), p);
      canvas.drawLine(Offset(x, y), Offset(x, y + dy * l), p);
    }
  }

  @override
  bool shouldRepaint(_Corners old) => old.color != color;
}

/// Numbered steps in one bordered block.
class _Steps extends StatelessWidget {
  const _Steps(this.steps);
  final List<(String, String)> steps;

  @override
  Widget build(BuildContext context) {
    final c = context.sb;
    final t = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(Sb.radius * 2),
      ),
      child: Column(
        children: [
          for (final (i, (title, body)) in steps.indexed)
            Container(
              decoration: BoxDecoration(
                border: i == 0 ? null : Border(top: BorderSide(color: c.rule)),
              ),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border.all(color: c.edge),
                      borderRadius: BorderRadius.circular(Sb.radiusSm),
                    ),
                    child: Text('${i + 1}', style: t.labelMedium!.copyWith(fontFamily: Sb.mono)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: t.bodyMedium!.copyWith(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text(body, style: t.bodySmall!.copyWith(color: c.muted)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
