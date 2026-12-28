import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:l3pl/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:l3pl/shift_store.dart';

void main() {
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

  testWidgets('Open shifts load across pages without duplicates',
      (tester) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      final first = calls.length == 1;
      final doc = {
        'name':
            'projects/demo/databases/(default)/documents/companies/owner/shifts/job',
        'fields': {
          'status': {'stringValue': 'open'},
          'title': {'stringValue': 'Baker'},
          'city': {'stringValue': 'Bonn'},
          'country': {'stringValue': 'Germany'},
          'contact': {'stringValue': '000'},
          'hourlyRateCents': {'integerValue': '1545'}
        }
      };
      return http.Response(
          jsonEncode({
            'documents': first
                ? [
                    {
                      'fields': {
                        'status': {'stringValue': 'cancelled'}
                      }
                    }
                  ]
                : [doc, doc],
            if (first) 'nextPageToken': 'page2'
          }),
          200);
    });
    await tester.pumpWidget(MaterialApp(
        home: Marketplace(
            shiftStore:
                ShiftStore(client, 'demo', 'owner', () async => 'test'))));
    await tester.pumpAndSettle();
    expect(calls.length, 2);
    expect(calls.last.url.queryParameters['pageToken'], 'page2');
    expect(calls.first.headers['Authorization'], 'Bearer test');
    expect(find.textContaining('Baker'), findsOneWidget);
    expect(find.text('Apply'), findsOneWidget);
  });
  test('Denied shift reads do not return empty results', () async {
    final store = ShiftStore(MockClient((_) async => http.Response('{}', 403)),
        'demo', 'owner', () async => 'test');
    await expectLater(store.loadOpen(), throwsStateError);
  });
}
