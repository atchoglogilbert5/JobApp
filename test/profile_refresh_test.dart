import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:job_app/marketplace.dart';
import 'package:job_app/company_store.dart';

void main() {
  for (final role in ['Company', 'Employee']) {
    testWidgets('$role profile refresh retrieves changes', (t) async {
      var count = 0;
      final client = MockClient((r) async {
        count++;
        return http.Response(
            jsonEncode({
              'fields': {
                for (final k in CompanyStore.keys)
                  k: {'stringValue': 'Value$count'}
              }
            }),
            200);
      });
      final company = role == 'Company';
      await t.pumpWidget(MaterialApp(
          home: Marketplace(
              companyStore: company
                  ? CompanyStore(client, 'demo', 'owner', () async => 'token')
                  : null,
              employeeStore: company
                  ? null
                  : EmployeeStore(
                      client, 'demo', 'worker', () async => 'token'))));
      await t.pumpAndSettle();
      if (company) {
        await t.tap(find.text('Employer'));
        await t.pumpAndSettle();
      }
      expect(find.text('Value1'), findsOneWidget);
      await t.tap(find.byTooltip('Refresh profile'));
      await t.pumpAndSettle();
      expect(find.text('Value2'), findsOneWidget);
    });
  }
}
