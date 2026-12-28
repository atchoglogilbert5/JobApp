import 'dart:convert';
import 'package:http/http.dart' as http;

class ShiftStore {
  ShiftStore(this.client, this.project, this.owner, this.token) {
    for (final value in [project, owner]) {
      if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(value))
        throw ArgumentError('Invalid path');
    }
  }
  final http.Client client;
  final String project, owner;
  final Future<String> Function() token;

  Future<List<({String id, List<String> details, int? cents})>>
      loadOpen() async {
    final auth = await token();
    if (auth.trim().isEmpty) throw StateError('Sign in required');
    final path =
        '/v1/projects/$project/databases/(default)/documents/companies/$owner/shifts';
    final rows = <({String id, List<String> details, int? cents})>[];
    final seen = <String>{};
    String? page;
    do {
      final r = await client.get(
          Uri.https('firestore.googleapis.com', path,
              {if (page != null) 'pageToken': page}),
          headers: {'Authorization': 'Bearer $auth'});
      if (r.statusCode != 200) throw StateError('Cannot read shifts');
      final data = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      for (final doc in data['documents'] as List? ?? const []) {
        final fields = doc['fields'];
        if (fields['status']?['stringValue'] != 'open') continue;
        final name = doc['name'] as String;
        final id = name.split('/').last;
        if (name != '${path.substring(4)}/$id' ||
            !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id))
          throw FormatException('Unexpected shift path');
        final rate = fields['hourlyRateCents']?['integerValue'];
        rows.add((
          id: id,
          details: [
            for (final k in ['title', 'city', 'country', 'contact'])
              fields[k]['stringValue'] as String
          ],
          cents: rate == null ? null : int.parse(rate as String)
        ));
      }
      page = data['nextPageToken'] as String?;
      if (page != null && !seen.add(page))
        throw FormatException('Repeated page');
    } while (page != null && page.isNotEmpty);
    return rows;
  }

  Future<String> save(List<String> details, int? cents, {String? id}) async {
    if (id != null && !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id))
      throw ArgumentError('Invalid shift');
    final auth = await token();
    if (auth.trim().isEmpty) throw StateError('Sign in required');
    final path =
        '/v1/projects/$project/databases/(default)/documents/companies/$owner/shifts';
    final headers = {
      'Authorization': 'Bearer $auth',
      'Content-Type': 'application/json'
    };
    final fields = {
      'title': {'stringValue': details[0]},
      'city': {'stringValue': details[1]},
      'country': {'stringValue': details[2]},
      'contact': {'stringValue': details[3]},
      'hourlyRateCents': cents == null
          ? {'nullValue': null}
          : {'integerValue': cents.toString()},
      if (id == null) 'status': {'stringValue': 'open'}
    };
    final body = jsonEncode({'fields': fields});
    final response = id == null
        ? await client.post(Uri.https('firestore.googleapis.com', path),
            headers: headers, body: body)
        : await client.patch(
            Uri.https('firestore.googleapis.com', '$path/$id', {
              'currentDocument.exists': 'true',
              'updateMask.fieldPaths': fields.keys.toList()
            }),
            headers: headers,
            body: body);
    if (response.statusCode != 200) throw StateError('Cannot save shift');
    final name = jsonDecode(utf8.decode(response.bodyBytes))['name'] as String;
    final key = name.split('/').last;
    if (name != '${path.substring(4)}/$key' ||
        !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(key) ||
        (id != null && id != key)) throw StateError('Invalid document');
    return key;
  }
}
