import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:l3pl/company_store.dart';
import 'package:l3pl/main.dart';

void main() {
  const requiredFields = {
    'name': {'stringValue': 'Example'},
    'city': {'stringValue': 'Bonn'},
    'country': {'stringValue': 'Germany'},
    'contact': {'stringValue': '000'},
  };
  MockClient responseFor(Object? data) =>
      MockClient((_) async => http.Response(jsonEncode(data), 200));

  test('Malformed employee profile fields throw FormatException', () async {
    for (final data in <Object?>[
      null,
      [],
      {},
      {'fields': []},
      {'fields': {}},
      for (final key in ['city', 'skills'])
        for (final invalid in [
          null,
          'plain text',
          {'integerValue': '1'},
          {'stringValue': false},
        ])
          {
            'fields': {...requiredFields, key: invalid},
          },
    ]) {
      final store = EmployeeStore(
          responseFor(data), 'demo', 'worker', () async => 'test');
      await expectLater(store.load(), throwsFormatException);
    }
  });

  test('Employee reads preserve optional field positions', () async {
    const base = ['Example', 'Bonn', 'Germany', '000'];
    final basic = responseFor({'fields': requiredFields});
    final extended = responseFor({
      'fields': {
        ...requiredFields,
        'availability': {'stringValue': 'Weekends'},
      },
    });
    EmployeeStore store(MockClient client) =>
        EmployeeStore(client, 'demo', 'worker', () async => 'test');
    expect(await store(basic).load(), base);
    expect(await store(extended).load(), [...base, '', 'Weekends', '']);
  });

  test('Shared profile parser preserves valid company reads', () async {
    final client = responseFor({
      'fields': {
        ...requiredFields,
        'street': {'stringValue': 'Example Road'},
      },
    });
    final store = CompanyStore(client, 'demo', 'company', () async => 'test');
    expect(await store.load(),
        ['Example', 'Bonn', 'Germany', '000', 'Example Road', '', '']);
  });

  testWidgets('Worker can recover a failed profile save and retry', (t) async {
    var writes = 0;
    final client = MockClient((request) async {
      if (request.method == 'GET') return http.Response('{}', 404);
      return http.Response('{}', ++writes == 1 ? 503 : 200);
    });
    await t.pumpWidget(MaterialApp(
        home: Marketplace(
            employeeStore:
                EmployeeStore(client, 'demo', 'worker', () async => 'test'))));
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }

    await tap('Create profile');
    final fields = find.byType(TextFormField);
    for (final item in ['Alex', 'Bonn', 'Germany', '123'].asMap().entries) {
      await t.enterText(fields.at(item.key), item.value);
    }
    await tap('Save profile');
    await tap('Create profile');
    expect(find.text('Alex'), findsOneWidget);
    await tap('Save profile');
    expect(writes, 2);
    expect(find.text('Alex'), findsOneWidget);
  });
  testWidgets(
    'Worker profile validates, saves and reloads skills and availability',
    (tester) async {
      String? saved;
      final client = MockClient((request) async {
        if (request.method == 'PATCH') saved = request.body;
        return http.Response(saved ?? '{}', saved == null ? 404 : 200);
      });
      Future<void> start() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Marketplace(
              key: UniqueKey(),
              employeeStore: EmployeeStore(
                client,
                'demo',
                'worker',
                () async => 'test',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tap(String text) async {
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      await start();
      await tap('Create profile');
      final fields = find.byType(TextFormField);
      final data = [
        'Example Worker',
        'Bonn',
        'Germany',
        'bad',
        'Cooking',
        'Weekends',
        'invalid',
      ];
      for (int i = 0; i < data.length; i++) {
        await tester.ensureVisible(fields.at(i));
        await tester.enterText(fields.at(i), data[i]);
      }
      await tap('Save profile');
      expect(find.text('Enter a phone number'), findsOneWidget);
      expect(find.text('Enter a valid contact email'), findsOneWidget);
      expect(saved, isNull);
      await tester.enterText(fields.at(3), '000');
      await tester.enterText(fields.at(6), 'worker@example.invalid');
      await tap('Save profile');
      expect(jsonDecode(saved!)['fields']['skills']['stringValue'], 'Cooking');
      await start();
      expect(find.textContaining('Weekends'), findsOneWidget);
      await tap('Example Worker');
      await tester.enterText(fields.at(5), 'Mondays');
      await tap('Save profile');
      await start();
      expect(find.textContaining('Mondays'), findsOneWidget);
      await tap('Employer');
      expect(find.textContaining('Mondays'), findsNothing);
    },
  );

  for (final denied in [false, true]) {
    testWidgets(
      denied
          ? 'Denied employee save keeps the previous profile'
          : 'Employee reads and edits stay in the employee document',
      (tester) async {
        final requests = <http.Request>[];
        final client = MockClient((request) async {
          requests.add(request);
          if (request.method == 'PATCH')
            return http.Response('{}', denied ? 403 : 200);
          return http.Response(
            jsonEncode({
              'fields': {
                'name': {'stringValue': 'Example Worker'},
                'city': {'stringValue': 'Bonn'},
                'country': {'stringValue': 'Germany'},
                'contact': {'stringValue': '000'},
              },
            }),
            200,
          );
        });
        await tester.pumpWidget(
          MaterialApp(
            home: Marketplace(
              employeeStore: EmployeeStore(
                client,
                'demo',
                'worker',
                () async => 'test',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Example Worker'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField).first,
          'Edited Worker',
        );
        await tester.tap(find.text('Save profile'));
        await tester.pumpAndSettle();
        expect(requests.map((r) => r.method), ['GET', 'PATCH']);
        for (final r in requests) {
          expect(r.url.path, endsWith('/employees/worker'));
          expect(r.headers['Authorization'], 'Bearer test');
        }
        expect(
          jsonDecode(requests.last.body)['fields']['name']['stringValue'],
          'Edited Worker',
        );
        expect(
          find.text(denied ? 'Example Worker' : 'Edited Worker'),
          findsOneWidget,
        );
        if (denied) expect(find.text('Profile was not saved.'), findsOneWidget);
        await tester.tap(find.text('Employer'));
        await tester.pumpAndSettle();
        expect(find.text('Create profile'), findsOneWidget);
      },
    );
  }
}
