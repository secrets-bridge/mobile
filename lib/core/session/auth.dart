// Who is signed in, to which control plane. The router follows this.
//
// Sign-in today is the api's local login (email and password), which
// returns the session cookie. Device pairing by QR from the console
// replaces it once the api supports it.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_error.dart';
import 'me.dart';
import 'session_store.dart';

sealed class AuthState {
  const AuthState();
}

class AuthBooting extends AuthState {
  const AuthBooting();
}

/// No control plane chosen yet.
class AuthNeedsServer extends AuthState {
  const AuthNeedsServer();
}

class AuthSignedOut extends AuthState {
  const AuthSignedOut(this.serverUrl, {this.notice});
  final String serverUrl;

  /// Why the user is here, for example an ended session.
  final String? notice;
}

class AuthSignedIn extends AuthState {
  const AuthSignedIn(this.serverUrl, this.me);
  final String serverUrl;
  final Me me;
}

final sessionStoreProvider = Provider<SessionStore>((ref) => SessionStore());

final authProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);

/// The api client for the chosen control plane, or null before one is
/// chosen.
final apiClientProvider = Provider<ApiClient?>((ref) {
  final url = switch (ref.watch(authProvider)) {
    AuthSignedOut(:final serverUrl) || AuthSignedIn(:final serverUrl) => serverUrl,
    _ => null,
  };
  if (url == null) return null;
  final store = ref.read(sessionStoreProvider);
  return ApiClient(
    serverUrl: url,
    session: store.session,
    onSessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// The api client for screens behind sign-in, where one always exists.
final apiProvider = Provider<ApiClient>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) throw StateError('No control plane chosen');
  return api;
});

class AuthController extends Notifier<AuthState> {
  SessionStore get _store => ref.read(sessionStoreProvider);

  @override
  AuthState build() {
    Future.microtask(_boot);
    return const AuthBooting();
  }

  Future<void> _boot() async {
    final url = await _store.serverUrl();
    if (url == null) {
      state = const AuthNeedsServer();
      return;
    }
    if (await _store.session() == null) {
      state = AuthSignedOut(url);
      return;
    }
    try {
      state = AuthSignedIn(url, await _fetchMe(url));
    } on ApiError catch (e) {
      if (e.unauthorized) await _store.clearSession();
      state = AuthSignedOut(url, notice: e.unauthorized ? 'Your session ended. Sign in again.' : e.display);
    }
  }

  /// Checks that [url] answers like a Secrets Bridge api, then keeps it.
  /// A signed-out `GET /api/v1/users/me` must answer 401 with a JSON
  /// error; anything else is not a control plane.
  Future<void> connect(String url) async {
    final probe = ApiClient(serverUrl: url, session: () async => null);
    try {
      await probe.get('/api/v1/users/me');
      throw const ApiError(status: 200, message: 'That address answered, but not like a Secrets Bridge control plane.');
    } on ApiError catch (e) {
      if (e.status != 401 || e.body == null) {
        if (e.isNetwork) rethrow;
        throw ApiError(
          status: e.status,
          message: 'That address answered, but not like a Secrets Bridge control plane.',
        );
      }
    }
    await _store.clearSession();
    await _store.setServerUrl(url);
    state = AuthSignedOut(url);
  }

  Future<void> signIn(String email, String password) async {
    final url = _serverUrl;
    if (url == null) return;
    final api = ApiClient(serverUrl: url, session: () async => null);
    final res = await api.login(email, password);
    await _store.setSession(res.session);
    state = AuthSignedIn(url, await _fetchMe(url));
  }

  /// Finishes a phone link (api#353): keeps the server and the session
  /// the console handed over.
  Future<void> signInLinked(String url, String token) async {
    await _store.setServerUrl(url);
    await _store.setSession(token);
    state = AuthSignedIn(url, await _fetchMe(url));
  }

  Future<void> refreshMe() async {
    final s = state;
    if (s is AuthSignedIn) state = AuthSignedIn(s.serverUrl, await _fetchMe(s.serverUrl));
  }

  /// Ends the session on the server (best effort) and forgets it here.
  Future<void> signOut() async {
    final url = _serverUrl;
    if (url == null) return;
    try {
      await ref.read(apiClientProvider)?.post('/api/v1/auth/logout');
    } on ApiError {
      // The local session goes either way.
    }
    await _store.clearSession();
    state = AuthSignedOut(url);
  }

  /// Forgets the session and the server, back to the connect screen.
  Future<void> forgetServer() async {
    await signOut();
    await _store.clearAll();
    state = const AuthNeedsServer();
  }

  /// Called by the api client on a 401 that isn't a step-up challenge.
  Future<void> sessionEnded() async {
    final url = _serverUrl;
    if (url == null || state is! AuthSignedIn) return;
    await _store.clearSession();
    state = AuthSignedOut(url, notice: 'Your session ended. Sign in again.');
  }

  String? get _serverUrl => switch (state) {
    AuthSignedOut(:final serverUrl) || AuthSignedIn(:final serverUrl) => serverUrl,
    _ => null,
  };

  Future<Me> _fetchMe(String url) async {
    final api = ApiClient(serverUrl: url, session: _store.session);
    return Me.fromJson(await api.get('/api/v1/users/me') as Map<String, dynamic>);
  }
}
