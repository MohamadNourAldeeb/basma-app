import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/net/api_client.dart';
import '../core/security/secure_store.dart';
import '../data/basma_api.dart';
import '../data/models.dart';
import 'photo_cache.dart';

class SavedServer {
  const SavedServer({required this.name, required this.url});
  final String name;
  final String url;
  Map<String, dynamic> toJson() => {'name': name, 'url': url};
  factory SavedServer.fromJson(Map<String, dynamic> j) => SavedServer(name: '${j['name'] ?? ''}', url: '${j['url'] ?? ''}');
}

enum SessionStatus { loading, noServer, loggedOut, loggedIn }

/// App-wide session: active server, saved servers, current user and API.
/// Server URLs are not secret and live in SharedPreferences; tokens live only
/// in [SecureStore].
class Session extends ChangeNotifier {
  Session({SecureStore? store}) : store = store ?? SecureStore();

  final SecureStore store;
  static const _kServer = 'server.active';
  static const _kServers = 'server.saved';

  SessionStatus status = SessionStatus.loading;
  String? serverUrl;
  List<SavedServer> servers = [];
  User? user;
  BasmaApi? _api;
  final photos = PhotoCache();

  BasmaApi get api => _api!;
  bool get isAdmin => user?.isAdmin ?? false;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    serverUrl = prefs.getString(_kServer);
    servers = _decodeServers(prefs.getString(_kServers));
    if (serverUrl == null) {
      status = SessionStatus.noServer;
      notifyListeners();
      return;
    }
    _buildApi();
    final access = await store.accessToken;
    final cached = await store.userJson;
    if (access == null) {
      status = SessionStatus.loggedOut;
      notifyListeners();
      return;
    }
    if (cached != null) {
      try {
        user = User.fromJson((jsonDecode(cached) as Map).cast<String, dynamic>());
      } catch (_) {}
    }
    try {
      // Re-validates the session and picks up role changes made by an admin.
      user = await api.me();
      await store.write('auth.user', jsonEncode(user!.toJson()));
      status = SessionStatus.loggedIn;
    } on ApiException catch (e) {
      if (e.isAuth || e.status == 403) {
        await _clearLocal();
        status = SessionStatus.loggedOut;
      } else {
        // Offline: keep the cached session; the server still enforces the role.
        status = user != null ? SessionStatus.loggedIn : SessionStatus.loggedOut;
      }
    }
    notifyListeners();
  }

  void _buildApi() {
    final client = ApiClient(
      baseUrl: serverUrl!,
      store: store,
      onSessionExpired: _expire,
      onUserRefreshed: (u) {
        user = u;
        notifyListeners();
      },
    );
    _api = BasmaApi(client);
  }

  bool _expiring = false;
  Future<void> _expire() async {
    if (_expiring || status != SessionStatus.loggedIn) return;
    _expiring = true;
    await _clearLocal();
    status = SessionStatus.loggedOut;
    _expiring = false;
    notifyListeners();
  }

  Future<void> login(String username, String password) async {
    final t = await api.login(username.trim(), password);
    if (t.access.isEmpty) throw const ApiException('استجابة غير متوقعة من السيرفر');
    await store.saveSession(access: t.access, refresh: t.refresh, userJson: jsonEncode(t.user.toJson()));
    api.c.setAccessToken(t.access);
    user = t.user;
    status = SessionStatus.loggedIn;
    notifyListeners();
  }

  Future<void> logout() async {
    final rt = await store.refreshToken;
    if (rt != null && _api != null) {
      try {
        await api.logout(rt); // revoke server-side
      } catch (_) {}
    }
    await _clearLocal();
    status = serverUrl == null ? SessionStatus.noServer : SessionStatus.loggedOut;
    notifyListeners();
  }

  Future<void> _clearLocal() async {
    await store.clearSession();
    _api?.c.setAccessToken(null);
    photos.clear();
    user = null;
  }

  /// Switching servers always logs out: accounts belong to one server.
  Future<void> useServer(String url) async {
    if (url == serverUrl && status != SessionStatus.noServer) return;
    if (status == SessionStatus.loggedIn) await logout();
    await _clearLocal();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kServer, url);
    serverUrl = url;
    _buildApi();
    status = SessionStatus.loggedOut;
    notifyListeners();
  }

  Future<void> saveServer(SavedServer s, {String? replaceUrl}) async {
    servers = [
      for (final e in servers)
        if (e.url != s.url && e.url != replaceUrl) e,
      s,
    ];
    await _persistServers();
  }

  Future<void> removeServer(String url) async {
    servers = servers.where((e) => e.url != url).toList();
    await _persistServers();
  }

  Future<void> _persistServers() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kServers, jsonEncode(servers.map((e) => e.toJson()).toList()));
    notifyListeners();
  }

  static List<SavedServer> _decodeServers(String? raw) {
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).whereType<Map>().map((e) => SavedServer.fromJson(e.cast<String, dynamic>())).toList();
    } catch (_) {
      return [];
    }
  }
}
