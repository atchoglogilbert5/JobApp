import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:l3pl/shift_store.dart';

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
      return http.Response(
          '{"name":"projects/demo/databases/(default)/documents/companies/owner/shifts/job"}',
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
    expect(requests.last.method, 'PATCH');
    expect(requests.last.url.path, endsWith('/companies/owner/shifts/job'));
    expect(requests.last.url.queryParametersAll['updateMask.fieldPaths'],
        isNot(contains('status')));
    expect(jsonDecode(requests.last.body)['fields']['hourlyRateCents'],
        equals({'nullValue': null}));
  });
  test('Denied shift posts return no document', () async {
    final store = ShiftStore(MockClient((_) async => http.Response('{}', 403)),
        'demo', 'owner', () async => 'test');
    await expectLater(store.save(details, null), throwsStateError);
  });
}
