import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:l3pl/passwordless_registration.dart';

void main() {
  final register = find.byType(ElevatedButton);
  late int completions;

  Future<void> showFlow(WidgetTester tester, RegistrationProvider provider) {
    completions = 0;
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PasswordlessRegistration(
            provider: provider,
            onVerified: () => completions++,
          ),
        ),
      ),
    );
  }

  testWidgets('Registration waits for verification and ignores duplicate taps',
      (tester) async {
    final prompt = Completer<RegistrationResult>();
    var calls = 0;
    await showFlow(tester, () {
      calls++;
      return prompt.future;
    });
    await tester.tap(register);
    await tester.tap(register);
    await tester.pump();
    expect(calls, 1);
    expect(completions, 0);
    expect(tester.widget<ElevatedButton>(register).onPressed, isNull);

    prompt.complete(RegistrationResult.verified);
    await tester.pumpAndSettle();
    expect(completions, 1);
    expect(register, findsNothing);
    expect(find.text('Verification complete.'), findsOneWidget);
  });

  testWidgets('Registration allows retry after cancellation and provider error',
      (tester) async {
    var calls = 0;
    await showFlow(tester, () async {
      calls++;
      if (calls == 1) return RegistrationResult.cancelled;
      if (calls == 2) throw StateError('provider detail');
      return RegistrationResult.verified;
    });

    await tester.tap(register);
    await tester.pumpAndSettle();
    expect(find.text('Registration cancelled.'), findsOneWidget);
    expect(completions, 0);

    await tester.tap(register);
    await tester.pumpAndSettle();
    expect(find.text('Verification failed. Please try again.'), findsOneWidget);
    expect(find.textContaining('provider detail'), findsNothing);
    expect(completions, 0);

    await tester.tap(register);
    await tester.pumpAndSettle();
    expect(completions, 1);
  });

  testWidgets('Registration ignores verification after disposal', (tester) async {
    final prompt = Completer<RegistrationResult>();
    await showFlow(tester, () => prompt.future);
    await tester.tap(register);
    await tester.pumpWidget(const SizedBox.shrink());
    prompt.complete(RegistrationResult.verified);
    await tester.pump();
    expect(completions, 0);
    expect(tester.takeException(), isNull);
  });
}
