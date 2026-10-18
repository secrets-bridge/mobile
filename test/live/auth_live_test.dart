import 'package:flutter_test/flutter_test.dart';
import 'package:secrets_bridge_mobile/core/api/api_client.dart';
import 'package:secrets_bridge_mobile/core/api/api_error.dart';
import 'package:secrets_bridge_mobile/core/session/me.dart';

import 'live_env.dart';

void main() {
  test('local sign-in returns a session that /users/me accepts', () async {
    final anon = ApiClient(serverUrl: liveApi!, session: () async => null);
    final res = await anon.login(approverEmail, livePassword);
    expect(res.session, isNotEmpty);

    final api = ApiClient(serverUrl: liveApi!, session: () async => res.session);
    final me = Me.fromJson(await api.get('/api/v1/users/me') as Map<String, dynamic>);
    expect(me.email, approverEmail);
    expect(me.can('secret.approve'), isTrue);

    await api.post('/api/v1/auth/logout');
    await expectLater(api.get('/api/v1/users/me'), throwsA(isA<ApiError>().having((e) => e.status, 'status', 401)));
  }, skip: liveSkip);

  test('a signed-out probe answers 401 with a JSON error, which connect relies on', () async {
    final anon = ApiClient(serverUrl: liveApi!, session: () async => null);
    await expectLater(
      anon.get('/api/v1/users/me'),
      throwsA(isA<ApiError>().having((e) => e.status, 'status', 401).having((e) => e.body, 'body', isNotNull)),
    );
  }, skip: liveSkip);

  test('a failed sign-in is an ApiError (unknown account, so no lockout counter moves)', () async {
    final anon = ApiClient(serverUrl: liveApi!, session: () async => null);
    await expectLater(anon.login('nobody@secrets-bridge.dev', 'wrong-password'), throwsA(isA<ApiError>()));
  }, skip: liveSkip);
}
