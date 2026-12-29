import 'package:flutter/material.dart';

enum RegistrationResult { verified, cancelled }

/// The provider owns the passwordless prompt and verification.
typedef RegistrationProvider = Future<RegistrationResult> Function();

class PasswordlessRegistration extends StatefulWidget {
  const PasswordlessRegistration({
    super.key,
    required this.provider,
    required this.onVerified,
  });

  final RegistrationProvider provider;
  final VoidCallback onVerified;

  @override
  State<PasswordlessRegistration> createState() =>
      _PasswordlessRegistrationState();
}

class _PasswordlessRegistrationState extends State<PasswordlessRegistration> {
  bool _pending = false;
  bool _verified = false;
  String? _message;

  Future<void> _register() async {
    if (_pending || _verified) return;
    setState(() {
      _pending = true;
      _message = null;
    });

    final RegistrationResult result;
    try {
      result = await widget.provider();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _pending = false;
        _message = 'Verification failed. Please try again.';
      });
      return;
    }

    if (!mounted) return;
    setState(() {
      _pending = false;
      _verified = result == RegistrationResult.verified;
      _message = _verified ? 'Verification complete.' : 'Registration cancelled.';
    });
    if (_verified) widget.onVerified();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!_verified)
          ElevatedButton(
            onPressed: _pending ? null : _register,
            child: Text(_pending ? 'Verifying…' : 'Register without a password'),
          ),
        if (_message != null)
          Semantics(liveRegion: true, child: Text(_message!)),
      ],
    );
  }
}
