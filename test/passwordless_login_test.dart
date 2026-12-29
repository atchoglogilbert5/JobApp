import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:l3pl/passwordless_login.dart';

void main() {
  final button = find.byType(FilledButton);
  final error = find.text('Sign-in failed. Please try again.');
  final users = <String>[];

  Future<void> showLogin(WidgetTester tester, PasswordlessProvider provider) {
    users.clear();
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PasswordlessLogin(provider: provider, onSignedIn: users.add),
        ),
      ),
    );
  }

  testWidgets('Passwordless login accepts one pending challenge at a time',
      (tester) async {
    final challenge = Completer<String?>();
    var calls = 0;
    await showLogin(tester, () {
      calls++;
      return challenge.future;
    });
    await tester.tap(button);
    await tester.pump();
    await tester.tap(button);
    expect(calls, 1);
    expect(users, isEmpty);
    challenge.complete('test-uid');
    await tester.pumpAndSettle();
    expect(users, ['test-uid']);
  });

  testWidgets('Passwordless login handles cancellation and retries safely',
      (tester) async {
    var attempts = 0;
    await showLogin(tester, () async {
      switch (++attempts) {
        case 1:
          return null;
        case 2:
          throw StateError('provider detail');
        case 3:
          return '   ';
        default:
          return 'test-uid';
      }
    });
    for (var i = 1; i <= 4; i++) {
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(error, i == 2 || i == 3 ? findsOneWidget : findsNothing);
      expect(find.textContaining('provider detail'), findsNothing);
      expect(users, i == 4 ? ['test-uid'] : isEmpty);
    }
  });

  testWidgets('Passwordless login ignores results after disposal',
      (tester) async {
    final challenge = Completer<String?>();
    await showLogin(tester, () => challenge.future);
    await tester.tap(button);
    await tester.pumpWidget(const SizedBox.shrink());
    challenge.complete('test-uid');
    await tester.pump();
    expect(users, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
