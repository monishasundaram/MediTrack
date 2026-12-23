// ignore_for_file: prefer_initializing_formals
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'api_client.dart';

typedef TokenReader = Future<String?> Function();

/// Calls that need a signed-in user. Wraps the single [ApiClient]:
///  * reads the stored access token on every call (never cached in memory),
///  * adds `utc_offset` so the server knows the user's "today",
///  * on 401 (expired / invalid token) tells the app to end the session.
class ProtectedApi {
  ProtectedApi({
    required ApiClient api,
    required TokenReader readToken,
    required Future<void> Function() onUnauthorized,
    int Function()? utcOffsetMinutes,
  })  : _api = api,
        _readToken = readToken,
        _onUnauthorized = onUnauthorized,
        _utcOffset =
            utcOffsetMinutes ?? (() => DateTime.now().timeZoneOffset.inMinutes);

  final ApiClient _api;
  final TokenReader _readToken;
  final Future<void> Function() _onUnauthorized;
  final int Function() _utcOffset;

  Future<Map<String, dynamic>> get(String path,
          {Map<String, dynamic>? query}) =>
      _call('GET', path, query: query);

  Future<Map<String, dynamic>> post(String path,
          {Map<String, dynamic>? body}) =>
      _call('POST', path, body: body);

  Future<Map<String, dynamic>> put(String path,
          {Map<String, dynamic>? body}) =>
      _call('PUT', path, body: body);

  Future<Map<String, dynamic>> patch(String path,
          {Map<String, dynamic>? body}) =>
      _call('PATCH', path, body: body);

  Future<Map<String, dynamic>> delete(String path) => _call('DELETE', path);

  /// [form] is a builder because a FormData can only be sent once.
  Future<Map<String, dynamic>> postForm(String path, FormData Function() form) =>
      _signedIn((token, query) =>
          _api.sendForm(path, form(), query: query, bearerToken: token));

  Future<Uint8List> getBytes(String path) => _signedIn((token, query) =>
      _api.getBytes(path, query: query, bearerToken: token));

  Future<Map<String, dynamic>> _call(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
  }) =>
      _signedIn((token, base) => _api.send(
            method,
            path,
            query: {...base, ...?query},
            body: body,
            bearerToken: token,
          ));

  Future<T> _signedIn<T>(
    Future<T> Function(String token, Map<String, dynamic> query) request,
  ) async {
    if (!_api.isConfigured) throw const ApiException(code: 'not_configured');
    final token = await _readToken();
    if (token == null || token.isEmpty) {
      await _onUnauthorized();
      throw const ApiException(statusCode: 401, code: 'not_authenticated');
    }
    try {
      return await request(token, {'utc_offset': _utcOffset()});
    } on ApiException catch (e) {
      if (e.statusCode == 401) await _onUnauthorized();
      rethrow;
    }
  }
}
