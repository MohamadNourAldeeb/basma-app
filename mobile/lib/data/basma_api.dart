import '../core/net/api_client.dart';
import 'models.dart';

/// Typed wrapper over the Basma API v1 contract. One method per route; the
/// screens and the assistant tools only talk to the server through this class.
class BasmaApi {
  BasmaApi(this.c);
  final ApiClient c;

  // ---- Auth ----
  Future<AuthTokens> login(String username, String password) async =>
      AuthTokens.fromJson(await c.postJson('/auth/login', {'username': username, 'password': password}, true));

  Future<void> logout(String refreshToken) => c.postJson('/auth/logout', {'refresh_token': refreshToken}, true);

  Future<User> me() async => User.fromJson(await c.getJson('/auth/me'));

  Future<void> changePassword(String current, String next) =>
      c.postJson('/auth/change-password', {'current_password': current, 'new_password': next});

  // ---- Search ----
  Future<SearchResult> search(List<int> jpeg, {String? groupId}) async => SearchResult.fromJson(
      await c.upload('/search', jpeg, fields: groupId == null ? null : {'group_id': groupId}));

  Future<void> searchFeedback(String searchId, bool correct) =>
      c.postJson('/search/${Uri.encodeComponent(searchId)}/feedback', {'correct': correct});

  Future<Paged<HistoryItem>> history({int page = 1, int pageSize = 30}) async => Paged.fromJson(
      await c.getJson('/search/history', query: {'page': page, 'page_size': pageSize}), HistoryItem.fromJson);

  // ---- Persons (admin) ----
  Future<Paged<Person>> persons({String? q, String? groupId, bool? singlePhoto, int page = 1, int pageSize = 30}) async =>
      Paged.fromJson(
        await c.getJson('/persons', query: {
          'q': q,
          'group_id': groupId,
          'single_photo': singlePhoto == true ? 'true' : null,
          'page': page,
          'page_size': pageSize,
        }),
        Person.fromJson,
      );

  Future<Person> person(String id) async => Person.fromJson(await c.getJson('/persons/${Uri.encodeComponent(id)}'));

  Future<Person> createPerson(Map<String, dynamic> body) async => Person.fromJson(await c.postJson('/persons', body));

  Future<Person> updatePerson(String id, Map<String, dynamic> body) async =>
      Person.fromJson(await c.patchJson('/persons/${Uri.encodeComponent(id)}', body));

  Future<void> deletePerson(String id) => c.delete('/persons/${Uri.encodeComponent(id)}');

  Future<PhotoUploadResult> addPhoto(String personId, List<int> jpeg) async =>
      PhotoUploadResult.fromJson(await c.upload('/persons/${Uri.encodeComponent(personId)}/photos', jpeg));

  Future<void> deletePhoto(String personId, String photoId) =>
      c.delete('/persons/${Uri.encodeComponent(personId)}/photos/${Uri.encodeComponent(photoId)}');

  // ---- Groups ----
  Future<List<Group>> groups() async =>
      (await c.getList('/groups')).whereType<Map>().map((e) => Group.fromJson(e.cast<String, dynamic>())).toList();

  // ---- Users (admin) ----
  Future<List<User>> users() async =>
      (await c.getList('/users')).whereType<Map>().map((e) => User.fromJson(e.cast<String, dynamic>())).toList();

  Future<User> createUser({required String username, required String fullName, required Role role, required String password}) async =>
      User.fromJson(await c.postJson('/users', {'username': username, 'full_name': fullName, 'role': role.name, 'password': password}));

  Future<User> updateUser(String id, {String? fullName, Role? role, bool? isActive}) async => User.fromJson(await c.patchJson(
        '/users/${Uri.encodeComponent(id)}',
        {
          'full_name': ?fullName,
          'role': ?role?.name,
          'is_active': ?isActive,
        },
      ));

  Future<void> resetPassword(String id, String newPassword) =>
      c.postJson('/users/${Uri.encodeComponent(id)}/reset-password', {'new_password': newPassword});

  // ---- Settings ----
  Future<AppSettings> settings() async => AppSettings.fromJson(await c.getJson('/settings'));
  Future<AppSettings> saveSettings(AppSettings s) async => AppSettings.fromJson(await c.putJson('/settings', s.toJson()));

  // ---- Dashboard / audit (admin) ----
  Future<Dashboard> dashboard() async => Dashboard.fromJson(await c.getJson('/stats/dashboard'));

  Future<Paged<AuditItem>> audit({String? date, String? userId, String? type, int page = 1, int pageSize = 50}) async =>
      Paged.fromJson(
        await c.getJson('/audit', query: {'date': date, 'user_id': userId, 'type': type, 'page': page, 'page_size': pageSize}),
        AuditItem.fromJson,
      );

  /// Logs an assistant question in the audit trail (text capped at 500 chars).
  Future<void> logAssistantQuestion(String q) =>
      c.postJson('/audit/assistant', {'question': q.length > 500 ? q.substring(0, 500) : q});
}
