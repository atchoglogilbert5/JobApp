import 'dart:convert';
import 'package:http/http.dart' as http;

class CompanyStore extends ProfileStore {
  CompanyStore(http.Client client, String project, String uid,
      Future<String> Function() idToken)
      : super._('companies', client, project, uid, idToken);
  static const keys = ProfileStore.keys;
  static const extra = ['street', 'contactPerson', 'email'];
  @override
  List<String> get optionalKeys => extra;
}

class EmployeeStore extends ProfileStore {
  EmployeeStore(http.Client client, String project, String uid,
      Future<String> Function() idToken)
      : super._('employees', client, project, uid, idToken);

  @override
  List<String> get optionalKeys => const ['skills', 'availability', 'email'];
}

sealed class ProfileStore {
  final String collection;
  ProfileStore._(
      this.collection, this.client, this.project, this.uid, this.idToken) {
    for (final part in [project, uid]) {
      if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(part)) {
        throw ArgumentError('Invalid profile path');
      }
    }
  }

  final http.Client client;
  final String project, uid;
  final Future<String> Function() idToken;
  static const keys = ['name', 'city', 'country', 'contact'];
  List<String> get optionalKeys => const [];
  Uri get document => Uri.https('firestore.googleapis.com',
      '/v1/projects/$project/databases/(default)/documents/$collection/$uid');

  Future<Map<String, String>> headers() async {
    final token = await idToken();
    if (token.trim().isEmpty) throw StateError('Sign in required');
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json'
    };
  }

  Future<void> save(List<String> values) async {
    final columns =
        values.length == keys.length ? keys : [...keys, ...optionalKeys];
    if (values.length != columns.length ||
        values.take(keys.length).any((v) => v.trim().isEmpty)) {
      throw ArgumentError('Incomplete profile');
    }
    final response = await client.patch(
        document.replace(queryParameters: {'updateMask.fieldPaths': columns}),
        headers: await headers(),
        body: jsonEncode({
          'fields': {
            for (var i = 0; i < columns.length; i++)
              columns[i]: {'stringValue': values[i].trim()}
          }
        }));
    if (response.statusCode != 200) throw StateError('Profile save failed');
  }

  Future<List<String>?> load() async {
    final response = await client.get(document, headers: await headers());
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) throw StateError('Profile read failed');
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    final fields = data is Map<String, dynamic> ? data['fields'] : null;
    if (fields is! Map<String, dynamic>) {
      throw const FormatException('Invalid profile fields');
    }

    String readField(String key) {
      final field = fields[key];
      final value = field is Map<String, dynamic> ? field['stringValue'] : null;
      if (value is! String) {
        throw FormatException('Invalid profile field: $key');
      }
      return value;
    }

    return [
      for (final key in keys) readField(key),
      if (optionalKeys.any(fields.containsKey))
        for (final key in optionalKeys)
          fields.containsKey(key) ? readField(key) : '',
    ];
  }
}
