import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:job_app/shift_store.dart';

void main() {
  test('Shift schedule is saved to Firestore', () async {
    late http.Request request;
    final store = ShiftStore(MockClient((r) async {
      request = r;
      return http.Response(
          '{"name":"projects/demo/databases/(default)/documents/companies/owner/shifts/job"}',
          200);
    }), 'demo', 'owner', () async => 'token');
    await store.save(
        ['Cook', 'Bonn', 'Germany', '000', '15', 'Friday 9-12'], 1500,
        id: 'job');
    expect(jsonDecode(request.body)['fields']['schedule']['stringValue'],
        'Friday 9-12');
    expect(request.url.queryParametersAll['updateMask.fieldPaths'],
        contains('schedule'));
  });
  const details = ['Cook', 'Bonn', 'Germany', '000'];
  test('Shift edits preserve status and reuse the created document', () async {
    final requests = <http.Request>[];
    final client = MockClient((r) async {
      requests.add(r);
      final key = r.url.queryParameters['documentId'] ?? r.url.pathSegments.last;
      return http.Response(
          '{"name":"projects/demo/databases/(default)/documents/companies/owner/shifts/$key"}',
          200);
    });
    final store = ShiftStore(client, 'demo', 'owner', () async => 'test');
    final id = await store.save(details, 1545);
    await store.save(details, null, id: id);
    expect(requests.first.method, 'POST');
    expect(requests.first.headers['Authorization'], 'Bearer test');
    final fields = jsonDecode(requests.first.body)['fields'];
    expect(fields['hourlyRateCents']['integerValue'], '1545');
    expect(fields['status']['stringValue'], 'open');
    expect(fields['id']['stringValue'], id);
    expect(jsonDecode(requests.last.body)['fields']['id']['stringValue'], id);
    expect(requests.last.method, 'PATCH');
    expect(requests.last.url.path, endsWith('/companies/owner/shifts/$id'));
    expect(requests.last.url.queryParametersAll['updateMask.fieldPaths'],
        isNot(contains('status')));
    expect(jsonDecode(requests.last.body)['fields']['hourlyRateCents'],
        equals({'nullValue': null}));
  });
  test('Timed out shift retries recover a committed create only once', () async {
    final ids = <String>[];
    final store = ShiftStore(MockClient((request) async {
      expect(request.method, 'POST');
      final id = request.url.queryParameters['documentId']!;
      ids.add(id);
      if (ids.length == 1) throw TimeoutException('Lost reply');
      if (ids.length == 2) {
        return http.Response('{"error":{"status":"ALREADY_EXISTS"}}', 409);
      }
      return http.Response('{"name":"${request.url.path.substring(4)}/$id"}', 200);
    }), 'demo', 'owner', () async => 'test');

    await expectLater(store.save(details, null), throwsA(isA<TimeoutException>()));
    expect(await store.save(details, null), ids.first);
    expect(ids[1], ids.first);
    expect(await store.save(details, null), isNot(ids.first));
  });

  test('Uncommitted shift retries keep their ID across other posts', () async {
    final ids = <String>[];
    final store = ShiftStore(MockClient((request) async {
      final id = request.url.queryParameters['documentId']!;
      ids.add(id);
      if (ids.length == 1) return http.Response('{}', 504);
      return http.Response('{"name":"${request.url.path.substring(4)}/$id"}', 200);
    }), 'demo', 'owner', () async => 'test');

    await expectLater(store.save(details, null), throwsStateError);
    expect(await store.save(details, 1500), isNot(ids.first));
    expect(await store.save(details, null), ids.first);
  });

  test('Denied shift posts return no document', () async {
    final store = ShiftStore(MockClient((_) async => http.Response('{}', 403)),
        'demo', 'owner', () async => 'test');
    await expectLater(store.save(details, null), throwsStateError);
  });
}
