import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:l3pl/firebase_auth_emulator.dart';

http.Response sessionResponse() => http.Response(jsonEncode({
  'localId': 'demo-uid',
  'email': 'worker@example.test',
  'idToken': 'emulator-token',
}), 200);

void main() {
  test('Auth emulator registration uses loopback endpoint and returns session', () async {
    final client = MockClient((req) async {
      expect(req.method, 'POST');
      expect(req.url.scheme, 'http');
      expect(req.url.host, '127.0.0.1');
      expect(req.url.port, 9099);
      expect(req.url.path, '/identitytoolkit.googleapis.com/v1/accounts:signUp');
      expect(req.url.queryParameters['key'], 'demo-key');
      expect(jsonDecode(req.body), {
        'email': 'worker@example.test',
        'password': 'demo-password',
        'returnSecureToken': true,
      });
      return sessionResponse();
    });
    final result = await FirebaseAuthEmulator(client).register(
      ' worker@example.test ', 'demo-password');
    expect(result.uid, 'demo-uid');
    expect(result.email, 'worker@example.test');
    expect(result.idToken, 'emulator-token');
    client.close();
  });
  test('Auth emulator login uses password endpoint', () async {
    final client = MockClient((req) async {
      expect(req.url.path, '/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword');
      return sessionResponse();
    });
    final result = await FirebaseAuthEmulator(client).login('worker@example.test', 'demo-password');
    expect(result.uid, 'demo-uid');
    client.close();
  });
  test('Auth emulator sanitizes authentication failures', () async {
    final client = MockClient((req) async =>
        http.Response(jsonEncode({'error': {'message': 'INVALID_PASSWORD'}}), 400));
    await expectLater(FirebaseAuthEmulator(client).login('worker@example.test', 'wrong'),
        throwsA(isA<AuthEmulatorException>().having((e) => e.code, 'code', 'INVALID_PASSWORD')));
    client.close();
  });
  test('Auth emulator rejects malformed session and invalid input', () async {
    var called = false;
    final client = MockClient((req) async {
      called = true;
      return http.Response('{}', 200);
    });
    final auth = FirebaseAuthEmulator(client);
    await expectLater(auth.register('', 'demo-password'), throwsA(isA<AuthEmulatorException>()));
    expect(called, isFalse);
    await expectLater(auth.login('worker@example.test', 'demo-password'),
      throwsA(isA<AuthEmulatorException>().having((e) => e.code, 'code', 'INVALID_RESPONSE')));
    client.close();
  });
}
