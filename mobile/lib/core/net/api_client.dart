import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

import '../../data/models.dart';
import '../security/secure_store.dart';

/// Error with an Arabic, user-facing message. Never contains tokens or bodies.
class ApiException implements Exception {
  const ApiException(this.message, {this.code, this.status});
  final String message;
  final String? code;
  final int? status;

  bool get isAuth => status == 401;
  @override
  String toString() => message;
}

const _apiPrefix = '/api/v1';

/// HTTP client for the Basma API.
/// - TLS validation is never disabled (default HttpClient behaviour).
/// - Bearer token attached to every request; on 401 the refresh token is used
///   once (single flight, rotating) and the request is retried; if refresh
///   fails the session is cleared via [onSessionExpired].
/// - No request/response logging, so no PII or tokens reach logs.
class ApiClient {
  ApiClient({required this.baseUrl, required this.store, required this.onSessionExpired, this.onUserRefreshed}) {
    _dio = Dio(BaseOptions(
      baseUrl: '$baseUrl$_apiPrefix',
      connectTimeout: const Duration(seconds: 10),
      sendTimeout: const Duration(seconds: 60),
      receiveTimeout: const Duration(seconds: 60),
      followRedirects: false, // never follow a redirect away from the configured server with our token
      headers: {'Accept': 'application/json'},
    ));
    _dio.interceptors.add(QueuedInterceptorsWrapper(
      onRequest: (o, h) async {
        if (o.extra['noAuth'] != true) {
          final t = _access ??= await store.accessToken;
          if (t != null) o.headers['Authorization'] = 'Bearer $t';
        }
        h.next(o);
      },
    ));
    _dio.interceptors.add(InterceptorsWrapper(onError: _onError));
  }

  final String baseUrl;
  final SecureStore store;
  final void Function() onSessionExpired;
  final void Function(User user)? onUserRefreshed;
  late final Dio _dio;
  String? _access;
  Completer<bool>? _refreshing;

  Dio get dio => _dio;

  void setAccessToken(String? t) => _access = t;

  Future<void> _onError(DioException e, ErrorInterceptorHandler h) async {
    final ro = e.requestOptions;
    if (e.response?.statusCode == 401 && ro.extra['noAuth'] != true && ro.extra['retried'] != true) {
      final ok = await refresh();
      if (ok) {
        try {
          ro.extra['retried'] = true;
          ro.headers['Authorization'] = 'Bearer $_access';
          final r = await _dio.fetch(ro);
          return h.resolve(r);
        } on DioException catch (e2) {
          return h.next(e2);
        }
      }
      onSessionExpired();
    }
    h.next(e);
  }

  /// Rotates the refresh token. Concurrent callers share one request.
  Future<bool> refresh() async {
    if (_refreshing != null) return _refreshing!.future;
    final c = _refreshing = Completer<bool>();
    try {
      final rt = await store.refreshToken;
      if (rt == null) {
        c.complete(false);
      } else {
        final r = await _dio.post<Map<String, dynamic>>('/auth/refresh',
            data: {'refresh_token': rt}, options: Options(extra: {'noAuth': true}));
        final tokens = AuthTokens.fromJson(r.data ?? const {});
        if (tokens.access.isEmpty) throw const ApiException('bad refresh');
        _access = tokens.access;
        await store.saveSession(
          access: tokens.access,
          refresh: tokens.refresh.isNotEmpty ? tokens.refresh : rt,
          userJson: tokens.user.id.isEmpty ? null : jsonEncode(tokens.user.toJson()),
        );
        if (tokens.user.id.isNotEmpty) onUserRefreshed?.call(tokens.user);
        c.complete(true);
      }
    } catch (_) {
      c.complete(false);
    } finally {
      _refreshing = null;
    }
    return c.future;
  }

  Future<T> _wrap<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw mapDioError(e);
    }
  }

  Future<Map<String, dynamic>> getJson(String path, {Map<String, dynamic>? query}) => _wrap(() async {
        final r = await _dio.get<dynamic>(path, queryParameters: _clean(query));
        return _asMap(r.data);
      });

  Future<List<dynamic>> getList(String path, {Map<String, dynamic>? query}) => _wrap(() async {
        final r = await _dio.get<dynamic>(path, queryParameters: _clean(query));
        final d = r.data;
        if (d is List) return d;
        if (d is Map && d['items'] is List) return d['items'] as List;
        return const [];
      });

  Future<Map<String, dynamic>> postJson(String path, [Object? body, bool noAuth = false]) => _wrap(() async {
        final r = await _dio.post<dynamic>(path, data: body, options: Options(extra: {'noAuth': noAuth}));
        return _asMap(r.data);
      });

  Future<Map<String, dynamic>> patchJson(String path, Object body) => _wrap(() async {
        final r = await _dio.patch<dynamic>(path, data: body);
        return _asMap(r.data);
      });

  Future<Map<String, dynamic>> putJson(String path, Object body) => _wrap(() async {
        final r = await _dio.put<dynamic>(path, data: body);
        return _asMap(r.data);
      });

  Future<void> delete(String path) => _wrap(() => _dio.delete<dynamic>(path));

  Future<Map<String, dynamic>> upload(String path, List<int> jpegBytes, {Map<String, String>? fields, CancelToken? cancel}) =>
      _wrap(() async {
        final form = FormData.fromMap({
          ...?fields,
          'file': MultipartFile.fromBytes(jpegBytes, filename: 'photo.jpg', contentType: DioMediaType('image', 'jpeg')),
        });
        final r = await _dio.post<dynamic>(path, data: form, cancelToken: cancel);
        return _asMap(r.data);
      });

  /// Downloads a protected photo into memory (photos are never public URLs
  /// and are never written to disk by the app).
  Future<List<int>> bytes(String urlOrPath) => _wrap(() async {
        final full = resolve(urlOrPath);
        final r = await _dio.get<List<int>>(full, options: Options(responseType: ResponseType.bytes));
        return r.data ?? const [];
      });

  /// Only same-origin URLs are allowed, so the bearer token cannot leak to
  /// another host via a crafted photo URL.
  String resolve(String urlOrPath) {
    final base = Uri.parse(baseUrl);
    final u = Uri.parse(urlOrPath);
    if (!u.hasScheme) {
      final p = urlOrPath.startsWith(_apiPrefix) ? urlOrPath : '$_apiPrefix/${urlOrPath.replaceFirst(RegExp('^/'), '')}';
      return '$baseUrl$p';
    }
    if (u.scheme != base.scheme || u.host != base.host || u.port != base.port) {
      throw const ApiException('رابط صورة من خارج السيرفر المحدد');
    }
    return urlOrPath;
  }

  static Map<String, dynamic>? _clean(Map<String, dynamic>? q) {
    if (q == null) return null;
    final m = <String, dynamic>{};
    q.forEach((k, v) {
      if (v != null && '$v'.isNotEmpty) m[k] = v;
    });
    return m;
  }

  static Map<String, dynamic> _asMap(Object? d) => d is Map ? d.cast<String, dynamic>() : <String, dynamic>{};
}

ApiException mapDioError(DioException e) {
  final status = e.response?.statusCode;
  final data = e.response?.data;
  String? code;
  String? msg;
  if (data is Map) {
    final err = data['error'];
    if (err is Map) {
      code = err['code']?.toString();
      msg = err['message']?.toString();
    } else if (data['detail'] is String) {
      msg = data['detail'] as String;
    }
  }
  if (msg != null && msg.length > 300) msg = msg.substring(0, 300);
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
      return const ApiException('انتهت مهلة الاتصال بالسيرفر. تحقق من الشبكة وحاول مجدداً.', code: 'TIMEOUT');
    case DioExceptionType.badCertificate:
      return const ApiException('شهادة السيرفر غير موثوقة. تم إيقاف الاتصال لحمايتك.', code: 'BAD_CERT');
    case DioExceptionType.connectionError:
      final inner = e.error;
      if (inner is HandshakeException || inner is TlsException) {
        return const ApiException('تعذّر إنشاء اتصال آمن (TLS) مع السيرفر.', code: 'TLS');
      }
      return const ApiException('تعذّر الوصول إلى السيرفر. تحقق من الرابط والشبكة.', code: 'UNREACHABLE');
    case DioExceptionType.cancel:
      return const ApiException('أُلغيت العملية', code: 'CANCELLED');
    default:
      break;
  }
  final fallback = switch (status) {
    400 => 'الطلب غير صالح',
    401 => 'انتهت الجلسة. سجّل الدخول مجدداً.',
    403 => 'ليست لديك صلاحية لهذه العملية',
    404 => 'غير موجود',
    409 => 'يوجد تعارض مع بيانات موجودة',
    413 => 'حجم الملف أكبر من المسموح',
    415 => 'نوع الملف غير مدعوم',
    422 => 'البيانات غير صالحة',
    429 => 'محاولات كثيرة. انتظر قليلاً ثم حاول مجدداً.',
    _ when status != null && status >= 500 => 'حدث خطأ في السيرفر. حاول لاحقاً.',
    _ => 'حدث خطأ غير متوقع',
  };
  return ApiException(msg ?? fallback, code: code, status: status);
}

/// Separate, unauthenticated client used to test a server before it is saved.
Future<HealthInfo> checkHealth(String baseUrl) async {
  final dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 6),
    receiveTimeout: const Duration(seconds: 6),
    followRedirects: false,
  ));
  final sw = Stopwatch()..start();
  try {
    Response<dynamic> r;
    try {
      r = await dio.get<dynamic>('$baseUrl$_apiPrefix/health');
    } on DioException catch (e) {
      if (e.response?.statusCode != 404) rethrow;
      r = await dio.get<dynamic>('$baseUrl/health');
    }
    sw.stop();
    final d = r.data;
    if (d is! Map || d['name'] != 'Basma API') {
      throw const ApiException('السيرفر يستجيب لكنه ليس سيرفر بصمة', code: 'NOT_BASMA');
    }
    return HealthInfo(name: '${d['name']}', version: '${d['version'] ?? ''}', latencyMs: sw.elapsedMilliseconds);
  } on DioException catch (e) {
    throw mapDioError(e);
  } finally {
    dio.close();
  }
}
