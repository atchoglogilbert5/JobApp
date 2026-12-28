import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:l3pl/company_store.dart';
import 'package:l3pl/main.dart';

void main() {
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
                'contact': {'stringValue': '000'}
              }
            }),
            200);
      });
      await tester.pumpWidget(MaterialApp(
          home: Marketplace(
              employeeStore: EmployeeStore(
                  client, 'demo', 'worker', () async => 'test'))));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Example Worker'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Edited Worker');
      await tester.tap(find.text('Save profile'));
      await tester.pumpAndSettle();
      expect(requests.map((r) => r.method), ['GET', 'PATCH']);
      for (final r in requests) {
        expect(r.url.path, endsWith('/employees/worker'));
        expect(r.headers['Authorization'], 'Bearer test');
      }
      expect(jsonDecode(requests.last.body)['fields']['name']['stringValue'],
          'Edited Worker');
      expect(find.text(denied ? 'Example Worker' : 'Edited Worker'),
          findsOneWidget);
      if (denied) expect(find.text('Profile was not saved.'), findsOneWidget);
      await tester.tap(find.text('Employer'));
      await tester.pumpAndSettle();
      expect(find.text('Create profile'), findsOneWidget);
    });
  }
}
