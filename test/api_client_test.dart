import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meditrack/core/network/api_client.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this._handler);
  final ResponseBody Function(RequestOptions options) _handler;
  RequestOptions? last;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    last = options;
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, Map<String, dynamic> body) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

ApiClient _client(_FakeAdapter adapter) => ApiClient(
      dio: Dio()..httpClientAdapter = adapter,
      baseUrl: 'http://test.local/',
    );

void main() {
  test('postJson sends the body to the path and returns the JSON map', () async {
    final adapter = _FakeAdapter((_) => _json(201, {'access_token': 'abc'}));
    final res = await _client(adapter)
        .postJson('/api/auth/login', {'email': 'a@b.co', 'password': 'x'});
    expect(res['access_token'], 'abc');
    expect(adapter.last!.path, '/api/auth/login');
    expect(adapter.last!.data, {'email': 'a@b.co', 'password': 'x'});
  });


  test('JSON array responses are exposed through the items field', () async {
    final adapter = _FakeAdapter((_) => ResponseBody.fromString(
      jsonEncode([{'id': 'circle-1'}]),
      200,
      headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
    ));
    final result = await _client(adapter).getJson('/api/family/circles');
    expect((result['items'] as List).single['id'], 'circle-1');
  });

  test('error responses expose status and the backend detail code only', () async {
    final adapter = _FakeAdapter(
      (_) => _json(409, {
        'detail': 'email_already_registered',
        'message': 'An account with this email already exists.',
      }),
    );
    await expectLater(
      _client(adapter).postJson('/api/auth/register', {}),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 409)
            .having((e) => e.code, 'code', 'email_already_registered')
            .having((e) => e.isNetwork, 'isNetwork', false),
      ),
    );
  });

  test('connection failures become isNetwork', () async {
    final adapter = _FakeAdapter((o) => throw DioException(
          requestOptions: o,
          type: DioExceptionType.connectionError,
        ));
    await expectLater(
      _client(adapter).postJson('/api/auth/login', {}),
      throwsA(isA<ApiException>().having((e) => e.isNetwork, 'isNetwork', true)),
    );
  });

  test('getJson sends the bearer token', () async {
    final adapter = _FakeAdapter((_) => _json(200, {'email': 'a@b.co'}));
    await _client(adapter).getJson('/api/auth/me', bearerToken: 'tok123');
    expect(adapter.last!.headers['Authorization'], 'Bearer tok123');
  });

  test('401 from /me surfaces as status 401 with the token code', () async {
    final adapter = _FakeAdapter(
      (_) => _json(401, {'detail': 'token_expired', 'message': 'expired'}),
    );
    await expectLater(
      _client(adapter).getJson('/api/auth/me', bearerToken: 't'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 401)
            .having((e) => e.code, 'code', 'token_expired'),
      ),
    );
  });

  test('an empty base URL means not configured', () {
    expect(ApiClient(baseUrl: '').isConfigured, isFalse);
    expect(ApiClient(baseUrl: 'http://10.0.2.2:8000/').isConfigured, isTrue);
  });
}
