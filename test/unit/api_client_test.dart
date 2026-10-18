import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secrets_bridge_mobile/core/api/api_client.dart';
import 'package:secrets_bridge_mobile/core/api/api_error.dart';

/// Answers every request with one canned response and records the
/// request it saw.
class Canned implements HttpClientAdapter {
  Canned(this.status, this.body, [this.headers = const {}]);
  final int status;
  final Object? body;
  final Map<String, List<String>> headers;
  RequestOptions? seen;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen = options;
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        ...headers,
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

ApiClient client(Canned adapter, {void Function()? ended, String? session = 'tok'}) {
  final dio = Dio(BaseOptions(baseUrl: 'https://cp.example.com', validateStatus: (_) => true))
    ..httpClientAdapter = adapter;
  return ApiClient(serverUrl: 'https://cp.example.com', session: () async => session, onSessionEnded: ended, dio: dio);
}

void main() {
  group('normalizeServerUrl', () {
    test('adds https to a bare host and drops trailing slashes and /api/v1', () {
      expect(normalizeServerUrl('cp.example.com').url, 'https://cp.example.com');
      expect(normalizeServerUrl(' https://cp.example.com/ ').url, 'https://cp.example.com');
      expect(normalizeServerUrl('https://cp.example.com/api/v1/').url, 'https://cp.example.com');
      expect(normalizeServerUrl('https://example.com/sb').url, 'https://example.com/sb');
    });

    test('refuses plain http except to localhost in debug', () {
      expect(normalizeServerUrl('http://cp.example.com', allowLocalHttp: true).error, isNotNull);
      expect(normalizeServerUrl('http://127.0.0.1:18081', allowLocalHttp: true).url, 'http://127.0.0.1:18081');
      expect(normalizeServerUrl('http://127.0.0.1:18081', allowLocalHttp: false).error, isNotNull);
      expect(normalizeServerUrl('ftp://cp.example.com').error, isNotNull);
      expect(normalizeServerUrl('').error, isNotNull);
    });
  });

  test('the session token comes from the sb_session cookie', () {
    expect(sessionFromSetCookie(['other=1; Path=/', 'sb_session=abc.def; Path=/; HttpOnly; Secure']), 'abc.def');
    expect(sessionFromSetCookie(['sb_session=; Max-Age=0']), isNull);
    expect(sessionFromSetCookie(null), isNull);
  });

  test('sends the session as a cookie and no Authorization header', () async {
    final a = Canned(200, {'ok': true});
    await client(a).get('/api/v1/users/me');
    expect(a.seen!.headers['Cookie'], 'sb_session=tok');
    expect(a.seen!.headers.containsKey('Authorization'), isFalse);
  });

  test('a step-up challenge is an ApiError with stepUp and does not end the session', () async {
    var ended = false;
    final a = Canned(
      401,
      {'error': 'step_up_required'},
      {
        'www-authenticate': ['step-up max_age=900 acr_values=mfa'],
      },
    );
    await expectLater(
      client(a, ended: () => ended = true).post('/api/v1/requests/r1/approve'),
      throwsA(
        isA<ApiError>().having((e) => e.stepUp, 'stepUp', isTrue).having((e) => e.code, 'code', 'step_up_required'),
      ),
    );
    expect(ended, isFalse);
  });

  test('a plain 401 ends the session', () async {
    var ended = false;
    final a = Canned(401, {'error': 'authentication required'});
    await expectLater(client(a, ended: () => ended = true).get('/api/v1/users/me'), throwsA(isA<ApiError>()));
    expect(ended, isTrue);
  });

  test('codes come from error_code, or from error when it is a code', () async {
    await expectLater(
      client(Canned(412, {'error': 'mfa_enrollment_required'})).post('/x'),
      throwsA(isA<ApiError>().having((e) => e.mfaEnrollmentRequired, 'mfaEnrollmentRequired', isTrue)),
    );
    await expectLater(
      client(
        Canned(409, {'error_code': 'workflow_in_use', 'message': '2 policy rules route to this workflow'}),
      ).delete('/x'),
      throwsA(
        isA<ApiError>()
            .having((e) => e.code, 'code', 'workflow_in_use')
            .having((e) => e.message, 'message', '2 policy rules route to this workflow'),
      ),
    );
    await expectLater(
      client(Canned(409, {'error': 'request is not pending'})).post('/x'),
      throwsA(
        isA<ApiError>()
            .having((e) => e.code, 'code', isNull)
            .having((e) => e.display, 'display', '409: request is not pending'),
      ),
    );
  });

  test('login without a session cookie is reported, not treated as signed in', () async {
    final a = Canned(200, {
      'token': 'legacy',
      'user': {'id': 'u'},
    });
    await expectLater(client(a, session: null).login('a@example.com', 'pw'), throwsA(isA<ApiError>()));
  });
}
