import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:job_app/marketplace.dart';

void main() {
  testWidgets('Advanced shift filters can be opened and reset', (tester) async {
    await tester.pumpWidget(const JobApp());
    await tester.tap(find.text('Load sample shifts'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Advanced filters'));
    await tester.pumpAndSettle();
    expect(find.text('Highest pay first'), findsOneWidget);
    await tester.tap(find.text('Reset'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Sample • Café service'), findsOneWidget);
  });
  testWidgets('Marketplace search filters sample shifts', (tester) async {
    await tester.pumpWidget(const JobApp());
    await tester.tap(find.text('Load sample shifts'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('shift-search')), 'Bonn');
    await tester.pumpAndSettle();
    expect(find.text('Sample • Café service'), findsOneWidget);
    expect(find.text('Sample • Event setup'), findsNothing);
  });
}
