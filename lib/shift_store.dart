import 'dart:async';
import 'dart:convert';
import 'dart:math';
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

  String _shiftPath(String id) {
    if (!RegExp(r'^[a-zA-Z0-9_-]+ creates share an ID. Identical confirmed shifts are distinct.
  final _uncertain = <String, String>{};

  String _newId() {
    final random = Random.secure();
    return 'shift_${base64Url.encode(List.generate(18, (_) => random.nextInt(256)))}';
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
      if (details.length > 5) 'schedule': {'stringValue': details[5].trim()},
      'title': {'stringValue': details[0]},
      'city': {'stringValue': details[1]},
      'country': {'stringValue': details[2]},
      'contact': {'stringValue': details[3]},
      'hourlyRateCents': cents == null
          ? {'nullValue': null}
          : {'integerValue': cents.toString()},
      if (id == null) 'status': {'stringValue': 'open'}
    };
    final retryKey = jsonEncode({'fields': fields});
    final retryId = id == null ? _uncertain[retryKey] : null;
    final documentId = id ?? retryId ?? _newId();
    fields['id'] = {'stringValue': documentId};
    final body = jsonEncode({'fields': fields});
    late http.Response response;
    if (id == null) {
      try {
        response = await client.post(
            Uri.https('firestore.googleapis.com', path, {'documentId': documentId}),
            headers: headers,
            body: body);
      } on TimeoutException {
        _uncertain[retryKey] = documentId;
        rethrow;
      } on http.ClientException {
        _uncertain[retryKey] = documentId;
        rethrow;
      }
      if (response.statusCode == 408 || response.statusCode >= 500) {
        _uncertain[retryKey] = documentId;
      }
      // A lost acknowledgement can leave the document already committed.
      if (retryId != null && response.statusCode == 409) {
        final data = jsonDecode(response.body);
        if (data is Map && data['error'] is Map &&
            data['error']['status'] == 'ALREADY_EXISTS') {
          _uncertain.remove(retryKey);
          return retryId;
        }
      }
    } else {
      response = await client.patch(
            Uri.https('firestore.googleapis.com', '$path/$id', {
              'currentDocument.exists': 'true',
              'updateMask.fieldPaths': fields.keys.toList()
            }),
            headers: headers,
            body: body);
    }
    if (response.statusCode != 200) throw StateError('Cannot save shift');
    final name = jsonDecode(utf8.decode(response.bodyBytes))['name'] as String;
    final key = name.split('/').last;
    if (name != '${path.substring(4)}/$key' ||
        !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(key) ||
        documentId != key) throw StateError('Invalid document');
    if (retryId != null) _uncertain.remove(retryKey);
    return key;
  }
}
).hasMatch(id)) throw ArgumentError('Invalid shift');
    return '/v1/projects/$project/databases/(default)/documents/companies/$owner/shifts/$id';
  }

  Future<Map<String, String>> _headers() async {
    final auth = await token();
    if (auth.trim().isEmpty) throw StateError('Sign in required');
    return {'Authorization': 'Bearer $auth', 'Content-Type': 'application/json'};
  }

  Future<Map<String, String>> applicants(String id) async {
    final result = <String, String>{};
    final headers = await _headers();
    String? page;
    do {
      final response = await client.get(Uri.https('firestore.googleapis.com',
          '${_shiftPath(id)}/applications', {if (page != null) 'pageToken': page}),
          headers: headers);
      if (response.statusCode != 200) throw StateError('Cannot load applicants');
      final data = jsonDecode(response.body);
      for (final doc in data['documents'] ?? []) {
        final fields = doc['fields'];
        final key = (doc['name'] as String).split('/').last;
        final name = fields['applicantName']?['stringValue'];
        if (fields['status']?['stringValue'] == 'applied') {
          result[key] = name is String && name.trim().isNotEmpty ? name : key;
        }
      }
      page = data['nextPageToken'] as String?;
    } while (page != null && page.isNotEmpty);
    return result;
  }

  Future<void> assignApplicant(String id, String employee) async {
    if (!RegExp(r'^[a-zA-Z0-9_-]+ creates share an ID. Identical confirmed shifts are distinct.
  final _uncertain = <String, String>{};

  String _newId() {
    final random = Random.secure();
    return 'shift_${base64Url.encode(List.generate(18, (_) => random.nextInt(256)))}';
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
      if (details.length > 5) 'schedule': {'stringValue': details[5].trim()},
      'title': {'stringValue': details[0]},
      'city': {'stringValue': details[1]},
      'country': {'stringValue': details[2]},
      'contact': {'stringValue': details[3]},
      'hourlyRateCents': cents == null
          ? {'nullValue': null}
          : {'integerValue': cents.toString()},
      if (id == null) 'status': {'stringValue': 'open'}
    };
    final retryKey = jsonEncode({'fields': fields});
    final retryId = id == null ? _uncertain[retryKey] : null;
    final documentId = id ?? retryId ?? _newId();
    fields['id'] = {'stringValue': documentId};
    final body = jsonEncode({'fields': fields});
    late http.Response response;
    if (id == null) {
      try {
        response = await client.post(
            Uri.https('firestore.googleapis.com', path, {'documentId': documentId}),
            headers: headers,
            body: body);
      } on TimeoutException {
        _uncertain[retryKey] = documentId;
        rethrow;
      } on http.ClientException {
        _uncertain[retryKey] = documentId;
        rethrow;
      }
      if (response.statusCode == 408 || response.statusCode >= 500) {
        _uncertain[retryKey] = documentId;
      }
      // A lost acknowledgement can leave the document already committed.
      if (retryId != null && response.statusCode == 409) {
        final data = jsonDecode(response.body);
        if (data is Map && data['error'] is Map &&
            data['error']['status'] == 'ALREADY_EXISTS') {
          _uncertain.remove(retryKey);
          return retryId;
        }
      }
    } else {
      response = await client.patch(
            Uri.https('firestore.googleapis.com', '$path/$id', {
              'currentDocument.exists': 'true',
              'updateMask.fieldPaths': fields.keys.toList()
            }),
            headers: headers,
            body: body);
    }
    if (response.statusCode != 200) throw StateError('Cannot save shift');
    final name = jsonDecode(utf8.decode(response.bodyBytes))['name'] as String;
    final key = name.split('/').last;
    if (name != '${path.substring(4)}/$key' ||
        !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(key) ||
        documentId != key) throw StateError('Invalid document');
    if (retryId != null) _uncertain.remove(retryKey);
    return key;
  }
}
).hasMatch(employee)) throw ArgumentError('Invalid employee');
    final path = _shiftPath(id);
    final headers = await _headers();
    final shift = await client.get(Uri.https('firestore.googleapis.com', path), headers: headers);
    if (shift.statusCode != 200) throw StateError('Cannot load shift');
    final data = jsonDecode(shift.body);
    final status = data['fields']?['status']?['stringValue'];
    final version = data['updateTime'];
    if ((status != 'open' && status != 'applied') || data['fields']?['assignedEmployeeId'] != null || version is! String) {
      throw StateError('Shift already assigned or unavailable');
    }
    final applicant = await client.get(Uri.https('firestore.googleapis.com', '$path/applications/$employee'), headers: headers);
    if (applicant.statusCode != 200) throw StateError('Applicant unavailable');
    final application = jsonDecode(applicant.body);
    final applicationVersion = application['updateTime'];
    if (application['fields']?['status']?['stringValue'] != 'applied' || applicationVersion is! String) throw StateError('Applicant unavailable');
    final response = await client.post(Uri.https('firestore.googleapis.com',
        '/v1/projects/$project/databases/(default)/documents:commit'), headers: headers,
        body: jsonEncode({'writes': [
          {'update': {'name': path.substring(4), 'fields': {
            'status': {'stringValue': 'assigned'}, 'assignedEmployeeId': {'stringValue': employee}
          }}, 'updateMask': {'fieldPaths': ['status', 'assignedEmployeeId']}, 'currentDocument': {'updateTime': version}},
          {'update': {'name': '${path.substring(4)}/applications/$employee', 'fields': {
            'status': {'stringValue': 'assigned'}
          }}, 'updateMask': {'fieldPaths': ['status']}, 'currentDocument': {'updateTime': applicationVersion}}
        ]}));
    if (response.statusCode != 200) throw StateError('Assignment conflict or denied');
  }

  // Only unresolved creates share an ID. Identical confirmed shifts are distinct.
  final _uncertain = <String, String>{};

  String _newId() {
    final random = Random.secure();
    return 'shift_${base64Url.encode(List.generate(18, (_) => random.nextInt(256)))}';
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
      if (details.length > 5) 'schedule': {'stringValue': details[5].trim()},
      'title': {'stringValue': details[0]},
      'city': {'stringValue': details[1]},
      'country': {'stringValue': details[2]},
      'contact': {'stringValue': details[3]},
      'hourlyRateCents': cents == null
          ? {'nullValue': null}
          : {'integerValue': cents.toString()},
      if (id == null) 'status': {'stringValue': 'open'}
    };
    final retryKey = jsonEncode({'fields': fields});
    final retryId = id == null ? _uncertain[retryKey] : null;
    final documentId = id ?? retryId ?? _newId();
    fields['id'] = {'stringValue': documentId};
    final body = jsonEncode({'fields': fields});
    late http.Response response;
    if (id == null) {
      try {
        response = await client.post(
            Uri.https('firestore.googleapis.com', path, {'documentId': documentId}),
            headers: headers,
            body: body);
      } on TimeoutException {
        _uncertain[retryKey] = documentId;
        rethrow;
      } on http.ClientException {
        _uncertain[retryKey] = documentId;
        rethrow;
      }
      if (response.statusCode == 408 || response.statusCode >= 500) {
        _uncertain[retryKey] = documentId;
      }
      // A lost acknowledgement can leave the document already committed.
      if (retryId != null && response.statusCode == 409) {
        final data = jsonDecode(response.body);
        if (data is Map && data['error'] is Map &&
            data['error']['status'] == 'ALREADY_EXISTS') {
          _uncertain.remove(retryKey);
          return retryId;
        }
      }
    } else {
      response = await client.patch(
            Uri.https('firestore.googleapis.com', '$path/$id', {
              'currentDocument.exists': 'true',
              'updateMask.fieldPaths': fields.keys.toList()
            }),
            headers: headers,
            body: body);
    }
    if (response.statusCode != 200) throw StateError('Cannot save shift');
    final name = jsonDecode(utf8.decode(response.bodyBytes))['name'] as String;
    final key = name.split('/').last;
    if (name != '${path.substring(4)}/$key' ||
        !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(key) ||
        documentId != key) throw StateError('Invalid document');
    if (retryId != null) _uncertain.remove(retryKey);
    return key;
  }
}
