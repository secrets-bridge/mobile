// Live tests talk to a running control plane (the local sbdev stack)
// and are skipped unless SB_LIVE_API is set:
//
//   SB_LIVE_API=http://127.0.0.1:18081 SB_LIVE_PASSWORD=... \
//     flutter test test/live
//
// They sign in as the dev seed users, so never point them at a shared
// environment.

import 'dart:io';

import 'package:secrets_bridge_mobile/core/api/api_client.dart';
import 'package:secrets_bridge_mobile/core/session/me.dart';

final liveApi = Platform.environment['SB_LIVE_API'];
final livePassword = Platform.environment['SB_LIVE_PASSWORD'] ?? '';
final liveSkip = liveApi == null ? 'SB_LIVE_API not set' : null;

const approverEmail = 'approver@secrets-bridge.dev';
const requesterEmail = 'requester@secrets-bridge.dev';

Future<({ApiClient api, String session, Me me})> signIn(String email) async {
  final res = await ApiClient(serverUrl: liveApi!, session: () async => null).login(email, livePassword);
  final api = ApiClient(serverUrl: liveApi!, session: () async => res.session);
  final me = Me.fromJson(await api.get('/api/v1/users/me') as Map<String, dynamic>);
  return (api: api, session: res.session, me: me);
}

/// A command that prints the approver's current TOTP code.
final totpCommand = Platform.environment['SB_LIVE_TOTP'];

Future<String> totp() async {
  final parts = totpCommand!.split(' ');
  final out = await Process.run(parts.first, parts.skip(1).toList());
  final code = RegExp(r'\b\d{6}\b').firstMatch('${out.stdout}')?.group(0);
  if (code == null) throw StateError('No TOTP code from "$totpCommand": ${out.stdout} ${out.stderr}');
  return code;
}
