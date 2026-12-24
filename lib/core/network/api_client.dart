import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Thrown for any non-2xx response or transport failure.
/// Deliberately carries NO request/response body so nothing sensitive
/// (passwords, tokens, medical data) can end up in logs.
class ApiException implements Exception {
  const ApiException({this.statusCode, this.code, this.isNetwork = false});
  final int? statusCode;

  /// Machine code from the backend's `detail` field, e.g.
  /// `invalid_credentials`, `email_already_registered`, `token_expired`.
  final String? code;
  final bool isNetwork;

  @override
  String toString() =>
      'ApiException(status: $statusCode, code: $code, network: $isNetwork)';
}

/// Minimal JSON client for the MediTrack FastAPI backend, built on Dio.
///
/// Base URL is supplied at run time, never hardcoded:
///   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
///
/// There is intentionally NO LogInterceptor: it would print request bodies,
/// and login/register bodies contain the password.
class ApiClient {
  ApiClient({Dio? dio, String? baseUrl})
      : _baseUrl = (baseUrl ?? const String.fromEnvironment('API_BASE_URL'))
            .replaceAll(RegExp(r'/+$'), ''),
        _dio = dio ?? Dio() {
    _dio.options
      ..baseUrl = _baseUrl
      ..connectTimeout = const Duration(seconds: 10)
      ..sendTimeout = const Duration(seconds: 15)
      ..receiveTimeout = const Duration(seconds: 20)
      ..contentType = Headers.jsonContentType
      ..headers['Accept'] = 'application/json';
  }

  final Dio _dio;
  final String _baseUrl;

  bool get isConfigured => _baseUrl.isNotEmpty;

  Future<Map<String, dynamic>> postJson(
    String path,
    Map<String, dynamic> body,
  ) =>
      _send(() => _dio.post<Object?>(path, data: body));

  /// GET with an optional `Authorization: Bearer <token>` header.
  Future<Map<String, dynamic>> getJson(String path, {String? bearerToken}) =>
      _send(
        () => _dio.get<Object?>(
          path,
          options: Options(
            headers: {
              if (bearerToken != null) 'Authorization': 'Bearer $bearerToken',
            },
          ),
        ),
      );

  /// Generic request used by the protected (signed-in) API layer.
  /// Empty bodies (e.g. 204 No Content) come back as an empty map.
  Future<Map<String, dynamic>> send(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
    String? bearerToken,
  }) =>
      _send(
        () => _dio.request<Object?>(
          path,
          data: body,
          queryParameters: query,
          options: Options(
            method: method,
            headers: {
              if (bearerToken != null) 'Authorization': 'Bearer $bearerToken',
            },
          ),
        ),
      );

  /// Multipart upload. Longer timeout: files are bigger than JSON.
  Future<Map<String, dynamic>> sendForm(
    String path,
    FormData form, {
    Map<String, dynamic>? query,
    String? bearerToken,
  }) =>
      _send(
        () => _dio.post<Object?>(
          path,
          data: form,
          queryParameters: query,
          options: Options(
            contentType: Headers.multipartFormDataContentType,
            sendTimeout: const Duration(seconds: 90),
            headers: {
              if (bearerToken != null) 'Authorization': 'Bearer $bearerToken',
            },
          ),
        ),
      );

  /// Downloads a private file into memory.
  Future<Uint8List> getBytes(
    String path, {
    Map<String, dynamic>? query,
    String? bearerToken,
  }) async {
    try {
      final res = await _dio.get<List<int>>(
        path,
        queryParameters: query,
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 90),
          headers: {
            if (bearerToken != null) 'Authorization': 'Bearer $bearerToken',
          },
        ),
      );
      return Uint8List.fromList(res.data ?? const []);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<Map<String, dynamic>> _send(
    Future<Response<Object?>> Function() request,
  ) async {
    try {
      final res = await request();
      return _asMap(res.data);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  static ApiException _toApiException(DioException e) {
    assert(() {
      // ignore: avoid_print
      print('API error: ${e.type} | ${e.error} | ${e.requestOptions.uri.path}');
      return true;
    }());
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return const ApiException(isNetwork: true);
      case DioExceptionType.badResponse:
        return ApiException(
          statusCode: e.response?.statusCode,
          code: _errorCode(_asMap(e.response?.data)),
        );
      default:
        return ApiException(isNetwork: e.error is SocketException);
    }
  }

  static Map<String, dynamic> _asMap(Object? data) {
    // Error bodies of a byte download arrive as bytes.
    if (data is List<int>) data = utf8.decode(data, allowMalformed: true);
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is List) return <String, dynamic>{'items': data};
    if (data is String && data.trim().isNotEmpty) {
      try {
        final d = jsonDecode(data);
        if (d is Map) return Map<String, dynamic>.from(d);
        if (d is List) return <String, dynamic>{'items': d};
      } on FormatException {
        // fall through
      }
    }
    return <String, dynamic>{};
  }

  static String? _errorCode(Map<String, dynamic> json) {
    final detail = json['detail'];
    if (detail is String) return detail;
    if (detail is Map && detail['code'] is String) {
      return detail['code'] as String;
    }
    return null;
  }
}

final apiClientProvider = Provider<ApiClient>((_) => ApiClient());
