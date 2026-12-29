import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:l3pl/main.dart';

void main() {
  testWidgets('Marketplace search filters sample shifts', (tester) async {
    await tester.pumpWidget(const L3App());
    await tester.tap(find.text('Load sample shifts'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('shift-search')), 'Bonn');
    await tester.pumpAndSettle();
    expect(find.text('Sample • Café service'), findsOneWidget);
    expect(find.text('Sample • Event setup'), findsNothing);
  });
}
