// The only way the app talks to the control plane.
//
// - HTTPS only. Plain http is accepted for localhost in debug builds,
//   for a local dev stack.
// - The session token rides as the api's `sb_session` cookie.
// - No request or response body is ever logged.
// - Every failure becomes an ApiError. A 401 that isn't a step-up
//   challenge means the session is over: onSessionEnded fires and the
//   router sends the user back to sign in.

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'api_error.dart';

const sessionCookieName = 'sb_session';

class ApiClient {
  ApiClient({required this.serverUrl, required this.session, this.onSessionEnded, Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: serverUrl,
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 20),
              sendTimeout: const Duration(seconds: 20),
              // Statuses are handled in _send, so dio never throws on them.
              validateStatus: (_) => true,
              responseType: ResponseType.json,
              followRedirects: false,
            ),
          );

  final String serverUrl;

  /// Reads the stored session token.
  final Future<String?> Function() session;

  /// Called on a 401 that isn't a step-up challenge.
  final void Function()? onSessionEnded;
  final Dio _dio;

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) => _send('GET', path, query: query);

  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body: body ?? const {});

  Future<dynamic> delete(String path) => _send('DELETE', path);

  /// POST /api/v1/auth/login. Returns the session token from the
  /// `sb_session` cookie and the response body.
  Future<({String session, Map<String, dynamic> body})> login(String email, String password) async {
    final res = await _raw('POST', '/api/v1/auth/login', body: {'email': email, 'password': password}, auth: false);
    _throwIfFailed(res, endedOn401: false);
    final token = sessionFromSetCookie(res.headers.map['set-cookie']);
    if (token == null) {
      throw const ApiError(
        status: 200,
        message: 'Signed in, but the control plane sent no session. Check that it runs with sessions enabled.',
      );
    }
    return (session: token, body: _asMap(res.data));
  }

  /// POST /api/v1/auth/device/claim (api#353): the phone hands over the
  /// one-time code it scanned and gets a match code and a poll token.
  Future<({String pairingId, String matchCode, String pollToken})> claimDevice(
    String code,
    String name,
    String platform,
  ) async {
    final res = await _raw(
      'POST',
      '/api/v1/auth/device/claim',
      body: {'code': code, 'name': name, 'platform': platform},
      auth: false,
    );
    _throwIfFailed(res, endedOn401: false);
    final b = _asMap(res.data);
    return (
      pairingId: b['pairing_id'].toString(),
      matchCode: b['match_code'].toString(),
      pollToken: b['poll_token'].toString(),
    );
  }

  /// POST /api/v1/auth/device/collect: null while the person hasn't
  /// confirmed on the console, then the session token, once.
  Future<String?> collectDevice(String pairingId, String pollToken) async {
    final res = await _raw(
      'POST',
      '/api/v1/auth/device/collect',
      body: {'pairing_id': pairingId, 'poll_token': pollToken},
      auth: false,
    );
    if (res.statusCode == 202) return null;
    _throwIfFailed(res, endedOn401: false);
    final token = sessionFromSetCookie(res.headers.map['set-cookie']);
    if (token == null) {
      throw const ApiError(status: 200, message: 'Linked, but the control plane sent no session.');
    }
    return token;
  }

  Future<dynamic> _send(String method, String path, {Map<String, dynamic>? query, Object? body}) async {
    final res = await _raw(method, path, query: query, body: body);
    _throwIfFailed(res, endedOn401: true);
    return res.data;
  }

  Future<Response<dynamic>> _raw(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? body,
    bool auth = true,
  }) async {
    final headers = <String, String>{'Accept': 'application/json'};
    if (auth) {
      final token = await session();
      if (token != null) headers['Cookie'] = '$sessionCookieName=$token';
    }
    try {
      return await _dio.request<dynamic>(
        path,
        data: body,
        queryParameters: query,
        options: Options(method: method, headers: headers, contentType: body == null ? null : Headers.jsonContentType),
      );
    } on DioException catch (e) {
      throw ApiError(status: null, message: _networkMessage(e));
    }
  }

  void _throwIfFailed(Response<dynamic> res, {required bool endedOn401}) {
    final status = res.statusCode ?? 0;
    if (status >= 200 && status < 300) return;

    final body = res.data is Map<String, dynamic> ? res.data as Map<String, dynamic> : null;
    final wwwAuth = (res.headers.value('www-authenticate') ?? '').toLowerCase();
    final stepUp = status == 401 && wwwAuth.contains('step-up');
    final message = (body?['message'] ?? body?['error'] ?? 'HTTP $status').toString();
    // Most handlers send the code itself as `error` (step_up_required,
    // mfa_enrollment_required, out_of_scope_project); newer ones send
    // `error_code` beside a sentence.
    final errorText = body?['error']?.toString();
    final codeFromError = errorText != null && RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(errorText) ? errorText : null;
    final err = ApiError(
      status: status,
      message: message,
      code: body?['error_code']?.toString() ?? codeFromError,
      stepUp: stepUp,
      body: body,
    );
    if (endedOn401 && err.unauthorized) onSessionEnded?.call();
    throw err;
  }

  static Map<String, dynamic> _asMap(Object? data) => data is Map<String, dynamic> ? data : const {};

  static String _networkMessage(DioException e) => switch (e.type) {
    DioExceptionType.connectionTimeout ||
    DioExceptionType.sendTimeout ||
    DioExceptionType.receiveTimeout => 'The control plane took too long to answer.',
    DioExceptionType.badCertificate => 'The control plane presented a certificate this device doesn\'t trust.',
    _ => 'Couldn\'t reach the control plane. Check the address and your connection.',
  };
}

/// Pulls the `sb_session` value out of Set-Cookie headers.
@visibleForTesting
String? sessionFromSetCookie(List<String>? setCookies) {
  for (final c in setCookies ?? const <String>[]) {
    final first = c.split(';').first.trim();
    if (first.startsWith('$sessionCookieName=')) {
      final v = first.substring(sessionCookieName.length + 1);
      if (v.isNotEmpty) return v;
    }
  }
  return null;
}

/// Turns what the user typed into the control plane's base URL, or
/// returns an error message. Accepts a bare host, adds https, drops a
/// trailing slash or `/api/v1`. Plain http only for localhost, and only
/// when [allowLocalHttp] (debug builds).
({String? url, String? error}) normalizeServerUrl(String input, {bool allowLocalHttp = kDebugMode}) {
  var s = input.trim();
  if (s.isEmpty) return (url: null, error: 'Enter the address of your Secrets Bridge.');
  if (!s.contains('://')) s = 'https://$s';
  final uri = Uri.tryParse(s);
  if (uri == null || uri.host.isEmpty) return (url: null, error: 'That isn\'t a valid address.');
  const local = {'localhost', '127.0.0.1', '::1', '10.0.2.2'};
  if (uri.scheme == 'http') {
    if (!(allowLocalHttp && local.contains(uri.host))) {
      return (url: null, error: 'Use https. Plain http is only allowed for a local dev stack.');
    }
  } else if (uri.scheme != 'https') {
    return (url: null, error: 'Use an https address.');
  }
  var path = uri.path.replaceAll(RegExp(r'/+$'), '');
  if (path.endsWith('/api/v1')) path = path.substring(0, path.length - '/api/v1'.length);
  final base = uri.replace(path: path, query: null, fragment: null).toString().replaceAll(RegExp(r'[?#]$'), '');
  return (url: base, error: null);
}
