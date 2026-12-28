import 'package:flutter/material.dart';
import 'package:l3pl/main.dart';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:l3pl/company_store.dart';

void main() {
  testWidgets('Retry loads the company profile after a failed read', (
    tester,
  ) async {
    int calls = 0;
    final client = MockClient((_) async {
      if (++calls == 1) return http.Response('{}', 503);
      return http.Response(
        jsonEncode({
          'fields': {
            for (final key in CompanyStore.keys)
              key: {
                'stringValue': key == 'name' ? 'Recovered company' : 'example',
              },
          },
        }),
        200,
      );
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Marketplace(
          companyStore: CompanyStore(
            client,
            'demo',
            'owner',
            () async => 'test',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not load company profile.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Recovered company'), findsNothing);
    await tester.tap(find.text('Employer'));
    await tester.pumpAndSettle();
    expect(find.text('Recovered company'), findsOneWidget);
  });
  testWidgets('Company profile loads in employer mode', (tester) async {
    final client = MockClient((_) async => http.Response(
        jsonEncode({
          'fields': {
            for (final key in CompanyStore.keys)
              key: {'stringValue': key == 'name' ? 'Example GmbH' : 'example'}
          }
        }),
        200));
    await tester.pumpWidget(MaterialApp(
        home: Marketplace(
            companyStore:
                CompanyStore(client, 'demo', 'owner', () async => 'test'))));
    await tester.pumpAndSettle();
    expect(find.text('Example GmbH'), findsNothing);
    await tester.tap(find.text('Employer'));
    await tester.pumpAndSettle();
    expect(find.text('Example GmbH'), findsOneWidget);
  });
  test('Company profile round trips through an authenticated document',
      () async {
    String? body;
    final client = MockClient((r) async {
      expect(r.headers['Authorization'], 'Bearer test');
      expect(r.url.path, endsWith('/companies/owner'));
      if (r.method == 'PATCH') {
        expect(r.url.queryParametersAll['updateMask.fieldPaths'],
            CompanyStore.keys);
        body = r.body;
        expect(jsonDecode(body!)['fields']['city']['stringValue'], 'Köln');
      }
      return http.Response(body ?? '{}', body == null ? 404 : 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    final store = CompanyStore(client, 'demo', 'owner', () async => 'test');
    expect(await store.load(), isNull);
    final data = ['Example', 'Köln', 'Germany', '000'];
    await store.save(data);
    expect(await store.load(), data);
  });
  test('Company writes reject missing login and access denial', () async {
    final client = MockClient((_) async => http.Response('{}', 403));
    for (final token in ['', 'test']) {
      await expectLater(
          CompanyStore(client, 'demo', 'owner', () async => token)
              .save(['Example', 'City', 'DE', '000']),
          throwsStateError);
    }
  });
}
