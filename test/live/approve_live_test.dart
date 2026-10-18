// End to end against the local sbdev stack: the requester asks for two
// values, the approver's inbox shows both, the approver approves one
// and rejects the other through a real TOTP step-up. The test creates
// its own requests and touches no others.
//
// Needs SB_LIVE_API, SB_LIVE_PASSWORD and SB_LIVE_TOTP (a command that
// prints the approver's current TOTP code, e.g. "../_dev/totp.sh approver").

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secrets_bridge_mobile/core/api/api_client.dart';
import 'package:secrets_bridge_mobile/core/api/api_error.dart';
import 'package:secrets_bridge_mobile/core/session/auth.dart';
import 'package:secrets_bridge_mobile/core/session/me.dart';
import 'package:secrets_bridge_mobile/core/session/session_store.dart';
import 'package:secrets_bridge_mobile/features/requests/data.dart';
import 'package:secrets_bridge_mobile/features/requests/models.dart';

import 'live_env.dart';

class _MemoryStore extends SessionStore {
  _MemoryStore(this._session);
  final String _session;
  @override
  Future<String?> session() async => _session;
}

class _SignedIn extends AuthController {
  _SignedIn(this._state);
  final AuthState _state;
  @override
  AuthState build() => _state;
}

Future<({ApiClient api, String session, Me me})> signIn(String email) async {
  final res = await ApiClient(serverUrl: liveApi!, session: () async => null).login(email, livePassword);
  final api = ApiClient(serverUrl: liveApi!, session: () async => res.session);
  final me = Me.fromJson(await api.get('/api/v1/users/me') as Map<String, dynamic>);
  return (api: api, session: res.session, me: me);
}

final totpCommand = Platform.environment['SB_LIVE_TOTP'];

Future<String> totp() async {
  final parts = totpCommand!.split(' ');
  final out = await Process.run(parts.first, parts.skip(1).toList());
  final code = RegExp(r'\b\d{6}\b').firstMatch('${out.stdout}')?.group(0);
  if (code == null) throw StateError('No TOTP code from "$totpCommand": ${out.stdout} ${out.stderr}');
  return code;
}

void main() {
  final skip = liveSkip ?? (totpCommand == null ? 'SB_LIVE_TOTP not set' : null);

  test(
    'approve and reject through step-up, seen from the inbox',
    () async {
      final requester = await signIn(requesterEmail);
      final approver = await signIn(approverEmail);
      final project = requester.me.projects.firstWhere((p) => p.name == 'Example Payments');

      Future<String> submit(String why) async {
        final r = await requester.api.post('/api/v1/requests/read', {
          'project_id': project.id,
          'environment': 'development',
          'target_provider_type': 'vault',
          'target_secret_ref': 'example/payments/dev/database',
          'target_keys': ['DB_PASSWORD'],
          'justification': why,
        });
        return (r as Map<String, dynamic>)['id'] as String;
      }

      final toApprove = await submit('mobile live test: approve through step-up');
      final toReject = await submit('mobile live test: reject through step-up');

      // The approver's inbox, computed by the app's own provider.
      final container = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(_MemoryStore(approver.session)),
          authProvider.overrideWith(() => _SignedIn(AuthSignedIn(liveApi!, approver.me))),
        ],
        retry: (_, _) => null,
      );
      addTearDown(container.dispose);
      final inbox = await container.read(inboxProvider.future);
      expect(inbox.approver, isTrue);
      final ids = inbox.items.map((r) => r.id).toSet();
      // The inbox checks the oldest 25; ours are the newest, so only
      // assert when they fit.
      // ignore: avoid_print
      print('inbox: ${inbox.items.length} waiting, truncated=${inbox.truncated}');
      if (!inbox.truncated) expect(ids, containsAll([toApprove, toReject]));

      // No fresh second factor yet: the api asks for one.
      ApiError? challenge;
      try {
        await approver.api.post('/api/v1/requests/$toApprove/approve', {'comment': 'ok from the app'});
      } on ApiError catch (e) {
        challenge = e;
      }
      // A session that verified in the last 15 minutes skips the challenge.
      if (challenge != null) {
        expect(challenge.stepUp, isTrue, reason: '$challenge');
        final factors = await approver.api.get('/api/v1/users/me/mfa/factors') as List;
        final factor = factors.cast<Map<String, dynamic>>().firstWhere((f) => f['kind'] == 'totp');
        final ch = await approver.api.post('/api/v1/auth/mfa/challenge', {'kind': 'totp'}) as Map<String, dynamic>;
        await approver.api.post('/api/v1/auth/mfa/verify', {
          'challenge_id': ch['challenge_id'],
          'factor_id': factor['id'],
          'code': await totp(),
        });
        await approver.api.post('/api/v1/requests/$toApprove/approve', {'comment': 'ok from the app'});
      }

      final approved = AccessRequest.fromJson(
        await approver.api.get('/api/v1/requests/$toApprove') as Map<String, dynamic>,
        detail: true,
      );
      expect(approved.votedBy(approver.me.id), isTrue);
      expect(approved.canDecide(approver.me), isFalse);
      expect(['approved', 'executed', 'pending'], contains(approved.status));

      // The step-up is still fresh, so reject goes straight through.
      await approver.api.post('/api/v1/requests/$toReject/reject', {'reason': 'mobile live test: not needed'});
      final rejected = AccessRequest.fromJson(
        await approver.api.get('/api/v1/requests/$toReject') as Map<String, dynamic>,
        detail: true,
      );
      expect(rejected.status, 'rejected');
      expect(rejected.rejectReason, 'mobile live test: not needed');

      // A second vote on the same request is refused.
      await expectLater(
        approver.api.post('/api/v1/requests/$toApprove/approve', {}),
        throwsA(isA<ApiError>().having((e) => e.status, 'status', 409)),
      );

      // The requester sees both in their own list.
      final mine = await requester.api.get('/api/v1/requests', query: {'requester_id': requester.me.id}) as List;
      expect(mine.cast<Map<String, dynamic>>().map((r) => r['id']), containsAll([toApprove, toReject]));
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
