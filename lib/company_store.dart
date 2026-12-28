import 'dart:convert';
import 'package:http/http.dart' as http;

class CompanyStore {
  CompanyStore(this.client, this.project, this.uid, this.idToken) {
    for (final part in [project, uid]) {
      if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(part)) {
        throw ArgumentError('Invalid company path');
      }
    }
  }

  final http.Client client;
  final String project, uid;
  final Future<String> Function() idToken;
  static const keys = ['name', 'city', 'country', 'contact'];
  Uri get document => Uri.https('firestore.googleapis.com',
      '/v1/projects/$project/databases/(default)/documents/companies/$uid');

  Future<Map<String, String>> headers() async {
    final token = await idToken();
    if (token.trim().isEmpty) throw StateError('Sign in required');
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json'
    };
  }

  Future<void> save(List<String> values) async {
    if (values.length != keys.length || values.any((v) => v.trim().isEmpty)) {
      throw ArgumentError('Incomplete profile');
    }
    final response = await client.patch(
        document.replace(queryParameters: {'updateMask.fieldPaths': keys}),
        headers: await headers(),
        body: jsonEncode({
          'fields': {
            for (var i = 0; i < keys.length; i++)
              keys[i]: {'stringValue': values[i].trim()}
          }
        }));
    if (response.statusCode != 200) throw StateError('Company save failed');
  }

  Future<List<String>?> load() async {
    final response = await client.get(document, headers: await headers());
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) throw StateError('Company read failed');
    final fields = jsonDecode(utf8.decode(response.bodyBytes))['fields'];
    return [for (final key in keys) fields[key]['stringValue'] as String];
  }
}
