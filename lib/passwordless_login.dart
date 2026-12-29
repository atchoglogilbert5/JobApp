import 'package:flutter/material.dart';

/// Authenticate an existing account and return its verified UID.
/// Return null on cancellation. The provider owns the passwordless challenge.
typedef PasswordlessProvider = Future<String?> Function();

class PasswordlessLogin extends StatefulWidget {
  const PasswordlessLogin({
    super.key,
    required this.provider,
    required this.onSignedIn,
  });

  final PasswordlessProvider provider;
  final ValueChanged<String> onSignedIn;

  @override
  State<PasswordlessLogin> createState() => _PasswordlessLoginState();
}

class _PasswordlessLoginState extends State<PasswordlessLogin> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _login() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });

    String? uid;
    try {
      uid = await widget.provider();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failed = true;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = uid != null && uid.trim().isEmpty;
    });
    if (uid != null && !_failed) widget.onSignedIn(uid);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FilledButton(
          onPressed: _busy ? null : _login,
          child: Text(_busy ? 'Signing in…' : 'Sign in without a password'),
        ),
        if (_failed) const Text('Sign-in failed. Please try again.'),
      ],
    );
  }
}
