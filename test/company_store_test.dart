import 'package:flutter/material.dart';
import 'package:job_app/marketplace.dart';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:job_app/company_store.dart';

void main() {
  testWidgets('Company form validates and edits extended contact details',
      (tester) async {
    await tester.pumpWidget(const JobApp());
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tap('Employer');
    await tap('Create profile');
    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(7));
    final values = [
      'Workshop',
      'Bonn',
      'Germany',
      '+49 000',
      'Example Road 1',
      'Demo Contact',
      'invalid'
    ];
    for (var i = 0; i < values.length; i++) {
      await tester.ensureVisible(fields.at(i));
      await tester.enterText(fields.at(i), values[i]);
    }
    await tap('Save profile');
    expect(find.text('Enter a valid contact email'), findsOneWidget);
    await tester.enterText(fields.last, 'demo@example.invalid');
    await tap('Save profile');
    expect(find.textContaining('Example Road 1'), findsOneWidget);
    await tap('Workshop');
    expect(find.text('demo@example.invalid'), findsOneWidget);
    await tester.enterText(fields.at(5), 'Updated Contact');
    await tap('Save profile');
    expect(find.textContaining('Updated Contact'), findsOneWidget);
    await tap('Employee');
    expect(find.textContaining('Updated Contact'), findsNothing);
  });
  test('Extended company details survive a Firestore round trip', () async {
    String? body;
    final client = MockClient((request) async {
      if (request.method == 'PATCH') {
        expect(request.url.queryParametersAll['updateMask.fieldPaths'],
            [...CompanyStore.keys, ...CompanyStore.extra, 'id']);
        body = request.body;
      }
      return http.Response(body!, 200);
    });
    final store = CompanyStore(client, 'demo', 'owner', () async => 'test');
    final values = [
      'Workshop',
      'Bonn',
      'DE',
      '000',
      'Demo 1',
      'Demo',
      'demo@example.invalid'
    ];
    await store.save(values);
    expect(await store.load(), values);
    values[6] = '';
    await store.save(values);
    expect(await store.load(), values);
  });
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
            [...CompanyStore.keys, 'id']);
        body = r.body;
        expect(jsonDecode(body!)['fields']['city']['stringValue'], 'Köln');
        expect(jsonDecode(body!)['fields']['id']['stringValue'], 'owner');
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
