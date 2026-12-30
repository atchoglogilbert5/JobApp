import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:job_app/application_store.dart';

http.Response validProfile() => http.Response('{"fields":{"name":{"stringValue":"Worker"}}}', 200);

void main() {
  test('Missing worker profile prevents application writes', () async {
    final store = ApplicationStore(MockClient((r) async {
      expect(r.method, 'GET');
      return http.Response('{}', 404);
    }), 'worker', () async => 'token');
    await expectLater(store.apply('demo', 'company', 'job'), throwsStateError);
  });
  test('Concurrent identical applications share one request', () async {
    var requests = 0;
    final store = ApplicationStore(MockClient((r) async {
      if (r.method == 'GET') return validProfile();
      requests++;
      return http.Response('{}', 200);
    }), 'worker', () async => 'test');

    final first = store.apply('demo', 'company', 'job');
    final second = store.apply('demo', 'company', 'job');
    await Future.wait([first, second]);
    expect(requests, 1);

    await store.apply('demo', 'company', 'job');
    expect(requests, 2);
  });

  test('A failed shared application allows a fresh retry', () async {
    var requests = 0;
    final store = ApplicationStore(MockClient((r) async {
      if (r.method == 'GET') return validProfile();
      requests++;
      return http.Response('{}', requests == 1 ? 503 : 200);
    }), 'worker', () async => 'test');

    await Future.wait([
      expectLater(store.apply('demo', 'company', 'job'), throwsStateError),
      expectLater(store.apply('demo', 'company', 'job'), throwsStateError),
    ]);
    expect(requests, 1);

    await store.apply('demo', 'company', 'job');
    expect(requests, 2);
  });

  test('Application retry checks existing worker status', () async {
    for (final status in ['applied', 'rejected']) {
      final client = MockClient((r) async {
        if (r.url.path.endsWith('/employees/worker')) return validProfile();
        if (r.method == 'POST') return http.Response('{}', 409);
        expect(r.url.path, endsWith('/applications/worker'));
        return http.Response(
            '{"fields":{"status":{"stringValue":"$status"}}}', 200);
      });
      final result = ApplicationStore(client, 'worker', () async => 'token')
          .apply('demo', 'company', 'job');
      await expectLater(
          result, status == 'applied' ? completes : throwsStateError);
    }
  });
  test('Application targets one employee document per shift', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      if (request.method == 'GET') return validProfile();
      requests.add(request);
      return http.Response('{}', 200);
    });
    await ApplicationStore(client, 'worker', () async => 'test')
        .apply('demo', 'company', 'job');
    final r = requests.single;
    expect(r.method, 'POST');
    expect(r.headers['Authorization'], 'Bearer test');
    expect(r.url.path, endsWith('/companies/company/shifts/job/applications'));
    expect(r.url.queryParameters['documentId'], 'worker');
    expect(jsonDecode(r.body)['fields']['status']['stringValue'], 'applied');
    expect(jsonDecode(r.body)['fields']['id']['stringValue'], r.url.queryParameters['documentId']);
  });
  test('Duplicate and denied applications do not report success', () async {
    for (final code in [403, 409]) {
      final store = ApplicationStore(
          MockClient((r) async => r.url.path.endsWith('/employees/worker') ? validProfile() : http.Response('{}', code)),
          'worker',
          () async => 'test');
      await expectLater(
          store.apply('demo', 'company', 'job'), throwsStateError);
    }
  });
  test('Invalid application paths and missing login make no request', () async {
    var count = 0;
    final store = ApplicationStore(MockClient((_) async {
      count++;
      return http.Response('{}', 200);
    }), 'worker', () async => '');
    await expectLater(
        store.apply('demo', 'company', '../job'), throwsArgumentError);
    await expectLater(store.apply('demo', 'company', 'job'), throwsStateError);
    expect(count, 0);
  });
}
