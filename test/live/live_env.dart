// Live tests talk to a running control plane (the local sbdev stack)
// and are skipped unless SB_LIVE_API is set:
//
//   SB_LIVE_API=http://127.0.0.1:18081 SB_LIVE_PASSWORD=... \
//     flutter test test/live
//
// They sign in as the dev seed users, so never point them at a shared
// environment.

import 'dart:io';

final liveApi = Platform.environment['SB_LIVE_API'];
final livePassword = Platform.environment['SB_LIVE_PASSWORD'] ?? '';
final liveSkip = liveApi == null ? 'SB_LIVE_API not set' : null;

const approverEmail = 'approver@secrets-bridge.dev';
const requesterEmail = 'requester@secrets-bridge.dev';
