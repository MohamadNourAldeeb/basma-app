import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// All secrets (tokens, Groq key) live here: Android Keystore-backed storage
/// and the iOS Keychain (this device only, not synced to iCloud, not in backups).
/// Nothing sensitive goes to SharedPreferences, logs or source code.
class SecureStore {
  SecureStore([FlutterSecureStorage? storage])
      : _s = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(resetOnError: true),
              iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
            );

  final FlutterSecureStorage _s;

  static const _access = 'auth.access';
  static const _refresh = 'auth.refresh';
  static const _user = 'auth.user';
  static const groqKey = 'assistant.groq_key';

  Future<String?> read(String key) async {
    try {
      return await _s.read(key: key);
    } catch (_) {
      return null; // corrupted keystore entry: treat as absent
    }
  }

  Future<void> write(String key, String? value) async {
    if (value == null || value.isEmpty) {
      await _s.delete(key: key);
    } else {
      await _s.write(key: key, value: value);
    }
  }

  Future<String?> get accessToken => read(_access);
  Future<String?> get refreshToken => read(_refresh);
  Future<String?> get userJson => read(_user);

  Future<void> saveSession({required String access, required String refresh, String? userJson}) async {
    await write(_access, access);
    await write(_refresh, refresh);
    if (userJson != null) await write(_user, userJson);
  }

  Future<void> clearSession() async {
    await _s.delete(key: _access);
    await _s.delete(key: _refresh);
    await _s.delete(key: _user);
  }
}
