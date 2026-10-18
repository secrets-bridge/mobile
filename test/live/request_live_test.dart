// End to end against the local sbdev stack: the requester asks for a
// key the way the app's form does (the environment's secrets, then a
// read request), sees it pending, and the approver rejects it so it
// doesn't linger. The test creates its own request and touches no
// others.
//
// Needs SB_LIVE_API, SB_LIVE_PASSWORD and SB_LIVE_TOTP.

import 'package:flutter_test/flutter_test.dart';
import 'package:secrets_bridge_mobile/core/api/api_error.dart';
import 'package:secrets_bridge_mobile/features/requests/data.dart';
import 'package:secrets_bridge_mobile/features/requests/models.dart';

import 'live_env.dart';

void main() {
  final skip = liveSkip ?? (totpCommand == null ? 'SB_LIVE_TOTP not set' : null);

  test(
    'request access the way the form does',
    () async {
      final requester = await signIn(requesterEmail);
      expect(requester.me.can('secret.request'), isTrue);
      final project = requester.me.projects.firstWhere((p) => p.name == 'Example Payments');
      final env = project.environments.firstWhere((e) => e.name == 'development');

      final secrets = readableSecrets(
        await requester.api.get('/api/v1/projects/${project.id}/environments/${env.id}/secrets'),
      );
      final secret = secrets.firstWhere((s) => s.ref == 'example/payments/dev/database');
      expect(secret.provider, 'vault');

      final created = await submitReadRequest(
        requester.api,
        projectId: project.id,
        environment: env.name,
        secret: secret,
        keys: ['DB_PASSWORD'],
        justification: 'mobile live test: request from the app form',
      );
      expect(created.status, 'pending');
      expect(created.type, 'read');
      expect(created.keys, ['DB_PASSWORD']);

      final mine = [
        for (final r in await requester.api.get('/api/v1/requests', query: {'requester_id': requester.me.id}) as List)
          AccessRequest.fromJson(r as Map<String, dynamic>),
      ];
      expect(mine.map((r) => r.id), contains(created.id));

      // A key outside the binding is refused with a code the form maps.
      if (!secret.allKeys) {
        try {
          await submitReadRequest(
            requester.api,
            projectId: project.id,
            environment: env.name,
            secret: secret,
            keys: ['NOT_A_BOUND_KEY'],
            justification: 'mobile live test: a key outside the binding',
          );
          fail('expected out_of_scope_key');
        } on ApiError catch (e) {
          expect(e.code, 'out_of_scope_key');
        }
      }

      // Tidy up: the approver rejects it (fresh second factor first).
      final approver = await signIn(approverEmail);
      final ch = await approver.api.post('/api/v1/auth/mfa/challenge', {'kind': 'totp'}) as Map<String, dynamic>;
      final factors = await approver.api.get('/api/v1/users/me/mfa/factors') as List;
      final totpFactor = factors.cast<Map<String, dynamic>>().firstWhere((f) => f['kind'] == 'totp');
      await approver.api.post('/api/v1/auth/mfa/verify', {
        'challenge_id': ch['challenge_id'],
        'factor_id': totpFactor['id'],
        'code': await totp(),
      });
      await approver.api.post('/api/v1/requests/${created.id}/reject', {'reason': 'mobile live test: tidy up'});
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
