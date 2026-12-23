import 'package:flutter_test/flutter_test.dart';
import 'package:meditrack/core/network/api_client.dart';
import 'package:meditrack/core/network/protected_api.dart';

import 'fakes.dart';

void main() {
  ProtectedApi build(
    FakeApiClient api, {
    String? token = 'tok',
    required List<String> events,
  }) =>
      ProtectedApi(
        api: api,
        readToken: () async => token,
        onUnauthorized: () async => events.add('unauthorized'),
        utcOffsetMinutes: () => 330,
      );

  test('sends the bearer token and the caller utc_offset', () async {
    final api = FakeApiClient(onSend: (_) => {'ok': true});
    final events = <String>[];
    final result = await build(api, events: events)
        .get('/api/dashboard/summary', query: {'limit': 5});
    expect(result, {'ok': true});
    final call = api.calls.single;
    expect(call.bearerToken, 'tok');
    expect(call.method, 'GET');
    expect(call.query, {'utc_offset': 330, 'limit': 5});
    expect(events, isEmpty);
  });

  test('supports write verbs with a body', () async {
    final api = FakeApiClient();
    final protected = build(api, events: []);
    await protected.put('/p', body: {'status': 'taken'});
    await protected.patch('/p', body: {'a': 1});
    await protected.delete('/p');
    expect(api.calls.map((c) => c.method), ['PUT', 'PATCH', 'DELETE']);
    expect(api.calls.first.body, {'status': 'taken'});
  });

  test('401 from the server ends the session and rethrows', () async {
    final api = FakeApiClient(
      onSend: (_) => throw const ApiException(statusCode: 401, code: 'token_expired'),
    );
    final events = <String>[];
    await expectLater(
      build(api, events: events).get('/api/medications'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'token_expired')),
    );
    expect(events, ['unauthorized']);
  });

  test('other errors do not end the session', () async {
    final api = FakeApiClient(
      onSend: (_) => throw const ApiException(statusCode: 500),
    );
    final events = <String>[];
    await expectLater(
        build(api, events: events).get('/x'), throwsA(isA<ApiException>()));
    expect(events, isEmpty);
  });

  test('without a stored token no request is sent', () async {
    final api = FakeApiClient();
    final events = <String>[];
    await expectLater(
      build(api, token: null, events: events).get('/api/medications'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
    );
    expect(api.calls, isEmpty);
    expect(events, ['unauthorized']);
  });

  test('unconfigured API base URL fails clearly', () async {
    final api = FakeApiClient(configured: false);
    final events = <String>[];
    await expectLater(
      build(api, events: events).get('/x'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'not_configured')),
    );
    expect(api.calls, isEmpty);
    expect(events, isEmpty);
  });
}
