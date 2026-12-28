import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

/// In-memory session from a local Firebase Authentication emulator.
/// Never persist or print its token; emulator tokens are NOT production credentials.
class EmulatorSession {
  const EmulatorSession({required this.uid, required this.email, required this.idToken});
  final String uid;
  final String email;
  final String idToken;
}

class AuthEmulatorException implements Exception {
  const AuthEmulatorException(this.code);
  final String code;
  @override
  String toString() => 'Auth emulator error: $code';
}

/// Local-only adapter. No Firebase production project or external API key needed.
/// A caller owns the injected HTTP client and must close it when done.
class FirebaseAuthEmulator {
  FirebaseAuthEmulator(this.client, {this.port = 9099}) {
    if (port < 1 || port > 65535) throw ArgumentError.value(port, 'port');
  }
  final http.Client client;
  final int port;
  static const timeout = Duration(seconds: 10);

  Future<EmulatorSession> register(String email, String password) =>
      _authenticate('signUp', email, password);

  Future<EmulatorSession> login(String email, String password) =>
      _authenticate('signInWithPassword', email, password);

  Future<EmulatorSession> _authenticate(String action, String email, String password) async {
    final address = email.trim();
    if (address.isEmpty || !address.contains('@') || password.isEmpty) {
      throw const AuthEmulatorException('INVALID_INPUT');
    }
    final uri = Uri(
      scheme: 'http',
      host: '127.0.0.1',
      port: port,
      path: '/identitytoolkit.googleapis.com/v1/accounts:$action',
      queryParameters: const {'key': 'demo-key'},
    );
    final http.Response response;
    try {
      response = await client.post(uri,
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'email': address, 'password': password, 'returnSecureToken': true}),
      ).timeout(timeout);
    } on TimeoutException {
      throw const AuthEmulatorException('EMULATOR_UNAVAILABLE');
    } on http.ClientException {
      throw const AuthEmulatorException('EMULATOR_UNAVAILABLE');
    }
    final Object? data;
    try {
      data = jsonDecode(response.body);
    } on FormatException {
      throw const AuthEmulatorException('INVALID_RESPONSE');
    }
    if (data is! Map<String, dynamic>) {
      throw const AuthEmulatorException('INVALID_RESPONSE');
    }
    if (response.statusCode != 200) {
      final error = data['error'];
      final message = error is Map ? error['message'] : null;
      const allowed = {'EMAIL_EXISTS', 'INVALID_LOGIN_CREDENTIALS', 'EMAIL_NOT_FOUND',
        'INVALID_PASSWORD', 'USER_DISABLED', 'INVALID_EMAIL', 'TOO_MANY_ATTEMPTS_TRY_LATER'};
      final code = message is String ? message.split(' : ').first : '';
      throw AuthEmulatorException(allowed.contains(code) ? code :
          (code.startsWith('WEAK_PASSWORD') ? 'WEAK_PASSWORD' : 'AUTH_FAILED'));
    }
    final uid = data['localId'], returnedEmail = data['email'], token = data['idToken'];
    if (uid is! String || uid.isEmpty || returnedEmail is! String ||
        returnedEmail.isEmpty || token is! String || token.isEmpty) {
      throw const AuthEmulatorException('INVALID_RESPONSE');
    }
    return EmulatorSession(uid: uid, email: returnedEmail, idToken: token);
  }
}
