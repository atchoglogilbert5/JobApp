import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:job_app/shift_store.dart';

void main() {
  test('Employer reads applicant names from own shift', () async {
    final store = ShiftStore(MockClient((r) async {
      expect(r.url.path, endsWith('/companies/company/shifts/job/applications'));
      return http.Response('{"documents":[{"name":"applications/worker","fields":{"status":{"stringValue":"applied"},"applicantName":{"stringValue":"Alex"}}}]}', 200);
    }), 'demo', 'company', () async => 'token');
    expect(await store.applicants('job'), {'worker':'Alex'});
  });
  test('Assignment atomically checks both document versions', () async {
    final store = ShiftStore(MockClient((r) async {
      if (r.method == 'GET') return http.Response('{"updateTime":"2026-01-01T00:00:00Z","fields":{"status":{"stringValue":"applied"}}}', 200);
      final writes = jsonDecode(r.body)['writes'];
      expect(writes.length, 2);
      expect(writes[0]['update']['fields']['assignedEmployeeId']['stringValue'], 'worker');
      expect(writes[0]['currentDocument']['updateTime'], isNotNull);
      expect(writes[1]['currentDocument']['updateTime'], isNotNull);
      return http.Response('{}', 409);
    }), 'demo', 'company', () async => 'token');
    await expectLater(store.assignApplicant('job','worker'), throwsStateError);
  });
}
