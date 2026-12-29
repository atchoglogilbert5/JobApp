import 'dart:convert';
import 'package:http/http.dart' as http;

class ApplicationStore {
  ApplicationStore(this.client, this.employee, this.token);
  final http.Client client;
  final String employee;
  final Future<String> Function() token;

  final _inFlight = <(String, String, String), Future<void>>{};

  Future<void> apply(String project, String company, String shift) {
    final key = (project, company, shift);
    return _inFlight.putIfAbsent(key, () {
      return _submit(project, company, shift).whenComplete(() {
        _inFlight.remove(key);
      });
    });
  }

  Future<void> _submit(String project, String company, String shift) async {
    for (final part in [project, company, shift, employee]) {
      if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(part))
        throw ArgumentError('Invalid application path');
    }
    final auth = await token();
    if (auth.trim().isEmpty) throw StateError('Sign in required');
    final profile = await client.get(
        Uri.https('firestore.googleapis.com',
            '/v1/projects/$project/databases/(default)/documents/employees/$employee'),
        headers: {'Authorization': 'Bearer $auth'});
    if (profile.statusCode != 200) throw StateError('Worker profile required');
    final name = jsonDecode(profile.body)['fields']?['name']?['stringValue'];
    if (name is! String || name.trim().isEmpty) throw StateError('Worker profile required');
    final response = await client.post(
        Uri.https(
            'firestore.googleapis.com',
            '/v1/projects/$project/databases/(default)/documents/companies/$company/shifts/$shift/applications',
            {
              'documentId': employee
            }),
        headers: {
          'Authorization': 'Bearer $auth',
          'Content-Type': 'application/json'
        },
        body: jsonEncode({
          'fields': {
            'id': {'stringValue': employee},
            'employeeId': {'stringValue': employee},
            'applicantName': {'stringValue': name.trim()},
            'shiftId': {'stringValue': shift},
            'companyId': {'stringValue': company},
            'status': {'stringValue': 'applied'}
          }
        }));
    if (response.statusCode == 409) {
      final existing = await client.get(
          Uri.https('firestore.googleapis.com',
              '/v1/projects/$project/databases/(default)/documents/companies/$company/shifts/$shift/applications/$employee'),
          headers: {'Authorization': 'Bearer $auth'});
      if (existing.statusCode == 200 &&
          jsonDecode(existing.body)['fields']?['status']?['stringValue'] ==
              'applied') return;
    }
    if (response.statusCode != 200) throw StateError('Application not saved');
  }
}
