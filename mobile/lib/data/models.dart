// Data models for the Basma API v1 (see /mnt/project-files/basma/api-contract.md
// and mobile/API_CONTRACT.md). Parsing is defensive: unknown fields are ignored
// and missing optional fields become null.

enum Role { admin, searcher }

Role parseRole(Object? v) => v == 'admin' ? Role.admin : Role.searcher;

String? _s(Object? v) => v?.toString();
double? _d(Object? v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);
int _i(Object? v, [int def = 0]) => v is num ? v.toInt() : (v is String ? int.tryParse(v) ?? def : def);
DateTime? _t(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
Map<String, dynamic> _m(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};
List<Map<String, dynamic>> _l(Object? v) => v is List ? v.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList() : const [];

class User {
  const User({required this.id, required this.username, required this.fullName, required this.role, this.isActive = true, this.lastLoginAt, this.searchesToday});
  final String id;
  final String username;
  final String fullName;
  final Role role;
  final bool isActive;
  final DateTime? lastLoginAt;
  final int? searchesToday;

  bool get isAdmin => role == Role.admin;

  factory User.fromJson(Map<String, dynamic> j) => User(
        id: _s(j['id']) ?? '',
        username: _s(j['username']) ?? '',
        fullName: _s(j['full_name']) ?? _s(j['username']) ?? '',
        role: parseRole(j['role']),
        isActive: j['is_active'] != false,
        lastLoginAt: _t(j['last_login_at']),
        searchesToday: j['searches_today'] == null ? null : _i(j['searches_today']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'full_name': fullName,
        'role': role.name,
        'is_active': isActive,
      };
}

class AuthTokens {
  const AuthTokens({required this.access, required this.refresh, required this.user});
  final String access;
  final String refresh;
  final User user;

  factory AuthTokens.fromJson(Map<String, dynamic> j) => AuthTokens(
        access: _s(j['access_token']) ?? '',
        refresh: _s(j['refresh_token']) ?? '',
        user: User.fromJson(_m(j['user'])),
      );
}

class Group {
  const Group({required this.id, required this.name, this.personCount = 0});
  final String id;
  final String name;
  final int personCount;
  factory Group.fromJson(Map<String, dynamic> j) =>
      Group(id: _s(j['id']) ?? '', name: _s(j['name']) ?? '', personCount: _i(j['person_count']));
}

class PersonPhoto {
  const PersonPhoto({required this.id, required this.url, this.createdAt});
  final String id;
  final String url;
  final DateTime? createdAt;
  factory PersonPhoto.fromJson(Map<String, dynamic> j) =>
      PersonPhoto(id: _s(j['id']) ?? '', url: _s(j['url']) ?? '', createdAt: _t(j['created_at']));
}

class Person {
  const Person({
    required this.id,
    required this.fullName,
    this.code,
    this.group,
    this.birthDate,
    this.phone,
    this.notes,
    this.photoCount = 0,
    this.primaryPhotoUrl,
    this.matchCount = 0,
    this.lastMatchedAt,
    this.photos = const [],
  });
  final String id;
  final String fullName;
  final String? code;
  final Group? group;
  final String? birthDate; // ISO date (yyyy-mm-dd)
  final String? phone;
  final String? notes;
  final int photoCount;
  final String? primaryPhotoUrl;
  final int matchCount;
  final DateTime? lastMatchedAt;
  final List<PersonPhoto> photos;

  factory Person.fromJson(Map<String, dynamic> j) {
    final g = j['group'];
    return Person(
      id: _s(j['id']) ?? '',
      fullName: _s(j['full_name']) ?? '',
      code: _s(j['code']),
      group: g is Map ? Group.fromJson(g.cast<String, dynamic>()) : null,
      birthDate: _s(j['birth_date']),
      phone: _s(j['phone']),
      notes: _s(j['notes']),
      photoCount: _i(j['photo_count']),
      primaryPhotoUrl: _s(j['primary_photo_url']),
      matchCount: _i(j['match_count']),
      lastMatchedAt: _t(j['last_matched_at']),
      photos: _l(j['photos']).map(PersonPhoto.fromJson).toList(),
    );
  }
}

class Paged<T> {
  const Paged({required this.items, required this.total, required this.page, required this.pageSize});
  final List<T> items;
  final int total;
  final int page;
  final int pageSize;
  bool get hasMore => page * pageSize < total;

  factory Paged.fromJson(Map<String, dynamic> j, T Function(Map<String, dynamic>) f) => Paged(
        items: _l(j['items']).map(f).toList(),
        total: _i(j['total']),
        page: _i(j['page'], 1),
        pageSize: _i(j['page_size'], 20),
      );
}

enum MatchStatus { match, possible, noMatch }

MatchStatus parseStatus(Object? v) => switch (v) {
      'match' => MatchStatus.match,
      'possible' => MatchStatus.possible,
      _ => MatchStatus.noMatch,
    };

class Candidate {
  const Candidate({required this.personId, required this.fullName, required this.similarity});
  final String personId;
  final String fullName;
  final double similarity;
  factory Candidate.fromJson(Map<String, dynamic> j) => Candidate(
      personId: _s(j['person_id']) ?? '', fullName: _s(j['full_name']) ?? '', similarity: _d(j['similarity']) ?? 0);
}

class SearchResult {
  const SearchResult({
    required this.searchId,
    required this.status,
    required this.similarity,
    required this.threshold,
    required this.strongThreshold,
    required this.elapsedMs,
    this.person,
    this.matchedPhotoUrl,
    this.candidates = const [],
  });
  final String searchId;
  final MatchStatus status;
  final double similarity;
  final double threshold;
  final double strongThreshold;
  final int elapsedMs;
  final Person? person;
  final String? matchedPhotoUrl;
  final List<Candidate> candidates;

  factory SearchResult.fromJson(Map<String, dynamic> j) {
    final status = parseStatus(j['status']);
    final p = j['person'];
    return SearchResult(
      searchId: _s(j['search_id']) ?? '',
      status: status,
      similarity: _d(j['similarity']) ?? 0,
      threshold: _d(j['threshold']) ?? 55,
      strongThreshold: _d(j['strong_threshold']) ?? 80,
      elapsedMs: _i(j['elapsed_ms']),
      // Defense in depth: never show personal data below the threshold even if
      // a misconfigured server sends it.
      person: status != MatchStatus.noMatch && p is Map ? Person.fromJson(p.cast<String, dynamic>()) : null,
      matchedPhotoUrl: status != MatchStatus.noMatch ? _s(j['matched_photo_url']) : null,
      candidates: status != MatchStatus.noMatch ? _l(j['candidates']).map(Candidate.fromJson).toList() : const [],
    );
  }
}

class HistoryItem {
  const HistoryItem({required this.searchId, required this.createdAt, required this.status, this.similarity, this.personName, this.feedback});
  final String searchId;
  final DateTime? createdAt;
  final MatchStatus status;
  final double? similarity;
  final String? personName;
  final bool? feedback;

  factory HistoryItem.fromJson(Map<String, dynamic> j) => HistoryItem(
        searchId: _s(j['search_id']) ?? '',
        createdAt: _t(j['created_at']),
        status: parseStatus(j['status']),
        similarity: _d(j['similarity']),
        personName: _s(j['person_name']),
        feedback: j['feedback'] is bool ? j['feedback'] as bool : null,
      );
}

class DuplicateWarning {
  const DuplicateWarning({required this.personId, required this.fullName, required this.similarity});
  final String personId;
  final String fullName;
  final double similarity;
}

class PhotoUploadResult {
  const PhotoUploadResult({required this.id, required this.url, this.duplicate});
  final String id;
  final String url;
  final DuplicateWarning? duplicate;

  factory PhotoUploadResult.fromJson(Map<String, dynamic> j) {
    final d = j['duplicate_warning'];
    return PhotoUploadResult(
      id: _s(j['id']) ?? '',
      url: _s(j['url']) ?? '',
      duplicate: d is Map
          ? DuplicateWarning(
              personId: _s(d['person_id']) ?? '',
              fullName: _s(d['full_name']) ?? '',
              similarity: _d(d['similarity']) ?? 0,
            )
          : null,
    );
  }
}

class DayCount {
  const DayCount(this.date, this.count);
  final DateTime? date;
  final int count;
}

class Dashboard {
  const Dashboard({
    required this.searchesToday,
    required this.matchRateToday,
    required this.personsTotal,
    required this.avgSearchMs,
    required this.week,
    required this.singlePhotoPersons,
  });
  final int searchesToday;
  final double matchRateToday; // 0..100
  final int personsTotal;
  final double avgSearchMs;
  final List<DayCount> week;
  final int singlePhotoPersons;

  factory Dashboard.fromJson(Map<String, dynamic> j) {
    var rate = _d(j['match_rate_today']) ?? 0;
    if (rate > 0 && rate <= 1) rate *= 100; // accept either a fraction or a percent
    return Dashboard(
      searchesToday: _i(j['searches_today']),
      matchRateToday: rate,
      personsTotal: _i(j['persons_total']),
      avgSearchMs: _d(j['avg_search_ms']) ?? 0,
      week: _l(j['week']).map((e) => DayCount(DateTime.tryParse('${e['date']}'), _i(e['count']))).toList(),
      singlePhotoPersons: _i(j['single_photo_persons']),
    );
  }
}

class VisibleFields {
  const VisibleFields({this.nameGroup = true, this.codeBirth = true, this.phone = true, this.notes = false});
  final bool nameGroup;
  final bool codeBirth;
  final bool phone;
  final bool notes;

  factory VisibleFields.fromJson(Map<String, dynamic> j) => VisibleFields(
        nameGroup: j['name_group'] != false,
        codeBirth: j['code_birth'] != false,
        phone: j['phone'] != false,
        notes: j['notes'] == true,
      );
  Map<String, dynamic> toJson() => {'name_group': nameGroup, 'code_birth': codeBirth, 'phone': phone, 'notes': notes};

  VisibleFields copyWith({bool? nameGroup, bool? codeBirth, bool? phone, bool? notes}) => VisibleFields(
        nameGroup: nameGroup ?? this.nameGroup,
        codeBirth: codeBirth ?? this.codeBirth,
        phone: phone ?? this.phone,
        notes: notes ?? this.notes,
      );
}

class AppSettings {
  const AppSettings({required this.visibleFields, required this.threshold, required this.strongThreshold});
  final VisibleFields visibleFields;
  final double threshold;
  final double strongThreshold;

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
        visibleFields: VisibleFields.fromJson(_m(j['visible_fields'])),
        threshold: _d(j['threshold']) ?? 55,
        strongThreshold: _d(j['strong_threshold']) ?? 80,
      );
  Map<String, dynamic> toJson() =>
      {'visible_fields': visibleFields.toJson(), 'threshold': threshold, 'strong_threshold': strongThreshold};
}

class AuditItem {
  const AuditItem({required this.id, required this.createdAt, required this.actorName, required this.type, required this.summary, this.similarity, this.status});
  final String id;
  final DateTime? createdAt;
  final String actorName;
  final String type;
  final String summary;
  final double? similarity;
  final MatchStatus? status;

  factory AuditItem.fromJson(Map<String, dynamic> j) => AuditItem(
        id: _s(j['id']) ?? '',
        createdAt: _t(j['created_at']),
        actorName: _s(_m(j['actor'])['full_name']) ?? '',
        type: _s(j['type']) ?? '',
        summary: _s(j['summary']) ?? '',
        similarity: _d(j['similarity']),
        status: j['status'] == null ? null : parseStatus(j['status']),
      );
}

class HealthInfo {
  const HealthInfo({required this.name, required this.version, required this.latencyMs});
  final String name;
  final String version;
  final int latencyMs;
}
