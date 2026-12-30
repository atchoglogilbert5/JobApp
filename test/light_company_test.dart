import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:job_app/marketplace.dart';

void main() {
  testWidgets('Company applications require a name and issue an ID before applying',
      (tester) async {
    await tester.pumpWidget(const JobApp());
    Future<void> tap(String label) async {
      final target = find.text(label).first;
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap('Load sample shifts');
    await tap('Apply as company');
    final field = find.byType(TextFormField);
    expect(field, findsOneWidget);
    await tester.enterText(field, '   ');
    await tap('Save profile');
    expect(find.text('Required'), findsOneWidget);
    await tap('Cancel');
    expect(find.textContaining('Company ID:'), findsNothing);
    expect(find.text('Status: applied'), findsNothing);

    await tap('Apply as company');
    await tester.enterText(field, 'Workshop');
    await tap('Save profile');
    expect(find.textContaining(RegExp(r'Company ID: C-\d+')), findsOneWidget);
    expect(find.text('Status: applied'), findsNothing);
    await tap('Apply as company');
    expect(find.text('Status: applied'), findsOneWidget);
    await tap('Employer');
    expect(find.text('Workshop'), findsOneWidget);
  });

  testWidgets('Local company profile keeps its ID after a name change',
      (tester) async {
    await tester.pumpWidget(const JobApp());
    await tester.tap(find.text('Employer'));
    await tester.pumpAndSettle();
    Future<void> rename(String label, String name) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, name);
      await tester.tap(find.text('Save profile'));
      await tester.pumpAndSettle();
    }

    await rename('Create profile', 'Workshop');
    final id = tester.widget<Text>(find.textContaining('Company ID:')).data!;
    await rename('Workshop', 'Studio');
    expect(find.text('Studio'), findsOneWidget);
    expect(find.text(id), findsOneWidget);
  });
}
