import 'package:flutter_test/flutter_test.dart';
import 'package:l3pl/main.dart';
import 'marketplace_test.dart' show fill, tapText;

void main() {
  Future<void> post(WidgetTester t) async {
    await t.pumpWidget(const L3App());
    await tapText(t, 'Employer');
    await tapText(t, 'Post shift');
    await fill(t, ['Baker', 'Bonn', 'Germany', '000', '15', 'Friday 09:00']);
    await tapText(t, 'Post');
  }

  testWidgets('Direct posting shows the shift schedule', (t) async {
    await post(t);
    expect(find.text('Friday 09:00'), findsOneWidget);
  });
  testWidgets('Workers can load and apply for sample shifts', (t) async {
    await t.pumpWidget(const L3App());
    await tapText(t, 'Load sample shifts');
    await tapText(t, 'Apply');
    expect(find.text('Status: applied'), findsOneWidget);
  });
  testWidgets('Employer list excludes sample shifts', (t) async {
    await post(t);
    await tapText(t, 'Employee');
    await tapText(t, 'Load sample shifts');
    await tapText(t, 'Employer');
    expect(find.text('My shifts (1)'), findsOneWidget);
    expect(find.text('Baker'), findsOneWidget);
  });
  testWidgets('Employer sees applicants for the selected shift', (t) async {
    await post(t);
    await tapText(t, 'Employee');
    await tapText(t, 'Apply');
    await tapText(t, 'Employer');
    expect(find.text('Applicants (1)'), findsOneWidget);
    expect(find.text('Demo employee'), findsOneWidget);
  });
  test('Only one applicant can be assigned per shift', () {
    final s = Shift('Baker', 'Bonn', 'Germany', '000');
    expect(s.apply('A'), isTrue);
    expect(s.apply('A'), isFalse);
    expect(s.apply('B'), isTrue);
    expect(s.assign('C'), isFalse);
    expect(s.assign('B'), isTrue);
    expect(s.assign('A'), isFalse);
    expect(s.assigned, 'B');
  });
}
