// What the app keeps between launches: the control plane's URL and the
// session token. Both live in the platform keystore (iOS Keychain,
// Android Keystore-wrapped AES-GCM, libsecret on Linux), never in plain
// preferences. Keychain items are this-device-only, so they don't
// migrate through backups to another phone; Android backups are
// switched off in the manifest.
//
// The session token is the value of the api's `sb_session` cookie. The
// app sends it back as a Cookie header; it is never logged.

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessionStore {
  SessionStore([FlutterSecureStorage? storage])
    : _s =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(accessibility: KeychainAccessibility.unlocked_this_device, synchronizable: false),
            aOptions: AndroidOptions(),
          );

  final FlutterSecureStorage _s;

  static const _serverKey = 'sb.server_url';
  static const _sessionKey = 'sb.session';

  Future<String?> serverUrl() => _s.read(key: _serverKey);
  Future<void> setServerUrl(String url) => _s.write(key: _serverKey, value: url);

  Future<String?> session() => _s.read(key: _sessionKey);
  Future<void> setSession(String token) => _s.write(key: _sessionKey, value: token);
  Future<void> clearSession() => _s.delete(key: _sessionKey);

  /// Forget the server too (used by "Connect to another control plane").
  Future<void> clearAll() async {
    await _s.delete(key: _sessionKey);
    await _s.delete(key: _serverKey);
  }
}
