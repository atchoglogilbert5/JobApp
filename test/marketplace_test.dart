import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:l3pl/main.dart';

Future<void> fill(WidgetTester tester, List<String> values) async {
  for (var i = 0; i < values.length; i++) {
    await tester.enterText(find.byType(TextFormField).at(i), values[i]);
  }
}
Future<void> tapText(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label).first);
  await tester.tap(find.text(label).first);
  await tester.pumpAndSettle();
}
void main() {
  testWidgets('Company switches isolate posts and leave the worker marketplace shared', (tester) async {
    await tester.pumpWidget(const L3App());
    await tapText(tester, 'Employer');

    Future<void> company(String previous, String name) async {
      await tapText(tester, previous);
      await fill(tester, [name, 'Essen', 'Germany', '012345']);
      await tapText(tester, 'Save profile');
    }

    Future<void> post(String title) async {
      await tapText(tester, 'Post shift');
      await fill(tester, [title, 'Essen', 'Germany', '012345']);
      await tapText(tester, 'Post');
    }

    await company('Create profile', 'Alpha');
    await post('Kitchen');
    await company('Alpha', 'Beta');
    expect(find.text('Kitchen'), findsNothing);
    await post('Reception');
    expect(find.text('Reception'), findsOneWidget);
    expect(find.text('My shifts (1)'), findsOneWidget);

    await company('Beta', 'Alpha');
    expect(find.text('Kitchen'), findsOneWidget);
    expect(find.text('Reception'), findsNothing);
    await company('Alpha', 'Gamma');
    expect(find.text('My shifts (0)'), findsOneWidget);
    expect(find.text('No shifts yet.'), findsOneWidget);
    expect(find.text('Kitchen'), findsNothing);
    expect(find.text('Reception'), findsNothing);

    await tapText(tester, 'Employee');
    expect(find.text('Kitchen'), findsOneWidget);
    expect(find.text('Reception'), findsOneWidget);
  });

  test('Hourly rates and worked-duration gross estimates use cents', () {
    expect(parseHourlyRate('15,50'), 1550);
    expect(parseHourlyRate('17'), 1700);
    expect(parseHourlyRate(''), isNull);
    expect(parseHourlyRate('-2'), isNull);
    expect(parseHourlyRate('12.123'), isNull);
    final shift = Shift('Service', 'Essen', 'Germany', '0123',
        hourlyRateCents: 1600);
    expect(shift.grossEstimateCents, isNull);
    shift.start = DateTime.utc(2026, 12, 28, 12);
    shift.end = shift.start!.add(const Duration(hours: 1, minutes: 30));
    expect(shift.grossEstimateCents, 2400);
    shift.end = shift.start!.subtract(const Duration(minutes: 1));
    expect(shift.grossEstimateCents, isNull);
  });
  testWidgets('Earnings are employee-only and show no payment claim', (tester) async {
    await tester.pumpWidget(const L3App());
    await tester.tap(find.byTooltip('Earnings'));
    await tester.pumpAndSettle();
    expect(find.text('Verified gross estimate: €0.00'), findsOneWidget);
    expect(find.text('Pending verification: €0.00'), findsOneWidget);
    expect(find.text('Demo estimates only; no payments have been made.'), findsOneWidget);
    await tapText(tester, 'Close');
    await tapText(tester, 'Employer');
    expect(find.byTooltip('Earnings'), findsNothing);
  });
  testWidgets('Empty marketplace starts in employee mode', (tester) async {
    await tester.pumpWidget(const L3App());
    expect(find.text('No shifts yet.'), findsOneWidget);
    expect(find.text('Post shift'), findsNothing);
  });
  testWidgets('Employee and company profiles remain separate', (tester) async {
    await tester.pumpWidget(const L3App());
    await tapText(tester, 'Create profile');
    await fill(tester, ['Demo Worker', 'Essen', 'Germany', '012345']);
    await tapText(tester, 'Save profile');
    expect(find.text('Demo Worker'), findsOneWidget);
    await tapText(tester, 'Employer');
    await tapText(tester, 'Create profile');
    await fill(tester, ['Demo Company', 'Dortmund', 'Germany', '098765']);
    await tapText(tester, 'Save profile');
    expect(find.text('Demo Company'), findsOneWidget);
    await tapText(tester, 'Employee');
    expect(find.text('Demo Worker'), findsOneWidget);
  });
  testWidgets('Existing employee and company profiles can be edited independently', (tester) async {
    await tester.pumpWidget(const L3App());
    await tapText(tester, 'Create profile');
    await fill(tester, ['Worker', 'Essen', 'Germany', '012345']);
    await tapText(tester, 'Save profile');
    await tapText(tester, 'Worker');
    await fill(tester, ['Updated worker', 'Dortmund', 'Germany', '012346']);
    await tapText(tester, 'Save profile');
    expect(find.text('Updated worker'), findsOneWidget);
    expect(find.textContaining('012346'), findsOneWidget);
    await tapText(tester, 'Employer');
    await tapText(tester, 'Create profile');
    await fill(tester, ['Company', 'Essen', 'Germany', '098765']);
    await tapText(tester, 'Save profile');
    await tapText(tester, 'Company');
    await fill(tester, ['Updated company', 'Dortmund', 'Germany', '098766']);
    await tapText(tester, 'Save profile');
    expect(find.text('Updated company'), findsOneWidget);
    expect(find.textContaining('098766'), findsOneWidget);
    await tapText(tester, 'Employee');
    expect(find.text('Updated worker'), findsOneWidget);
  });
  testWidgets('Employer sees assigned worker contact and employee sees business contact', (tester) async {
    await tester.pumpWidget(const L3App());
    await tapText(tester, 'Create profile');
    await fill(tester, ['Demo Worker', 'Essen', 'Germany', '012345']);
    await tapText(tester, 'Save profile');
    await tapText(tester, 'Employer');
    await tapText(tester, 'Post shift');
    await fill(tester, ['Service', 'Essen', 'Germany', '098765']);
    await tapText(tester, 'Post');
    expect(find.text('Employee contact: 012345'), findsNothing);
    await tapText(tester, 'Employee');
    expect(find.text('Contact: 098765'), findsOneWidget);
    await tapText(tester, 'Apply');
    await tapText(tester, 'Employer');
    expect(find.text('Employee contact: 012345'), findsNothing);
    expect(find.text('Demo Worker'), findsOneWidget);
    expect(find.text('Reject application'), findsOneWidget);
    await tapText(tester, 'Assign');
    expect(find.text('Assigned employee: Demo Worker'), findsOneWidget);
    expect(find.text('Employee contact: 012345'), findsOneWidget);
    await tapText(tester, 'Employee');
    expect(find.text('Employee contact: 012345'), findsNothing);
    expect(find.text('Contact: 098765'), findsOneWidget);
  });
  testWidgets('Shift posting, application, assignment and attendance', (tester) async {
    await tester.pumpWidget(const L3App());
    await tapText(tester, 'Employer');
    await tapText(tester, 'Post shift');
    await fill(tester, ['Event service', 'Essen', 'Germany', '012345']);
    await tapText(tester, 'Post');
    expect(find.text('Event service'), findsOneWidget);
    await tapText(tester,'Employee');
    await tapText(tester,'Create profile');
    await fill(tester,['Kim','Bonn','Germany','123']);
    await tapText(tester,'Save profile');
    await tapText(tester, 'Apply');
    expect(find.text('Status: applied'), findsOneWidget);
    await tapText(tester, 'Employer');
    await tapText(tester, 'Reject application');
    expect(find.text('Status: open'), findsOneWidget);
    await tapText(tester, 'Employee');
    await tapText(tester, 'Apply');
    await tapText(tester, 'Employer');
    await tapText(tester, 'Assign');
    await tapText(tester, 'Employee');
    await tapText(tester, 'Decline shift');
    expect(find.text('Status: open'), findsOneWidget);
    await tapText(tester, 'Apply');
    await tapText(tester, 'Employer');
    await tapText(tester, 'Assign');
    await tapText(tester, 'Employee');
    await tapText(tester, 'Accept shift');
    expect(find.text('Status: accepted'), findsOneWidget);
    await tapText(tester, 'Clock in');
    expect(find.text('Status: working'), findsOneWidget);
    await tapText(tester, 'Clock out');
    expect(find.text('Status: completed'), findsOneWidget);
    await tapText(tester, 'Employer');
    await tapText(tester, 'Verify hours');
    expect(find.text('Hours verified'), findsOneWidget);
    await tapText(tester, 'Employee');
    await tester.tap(find.byTooltip('Work history'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('Event service')), findsOneWidget);
    expect(find.textContaining('minutes • Hours verified'), findsOneWidget);
    await tapText(tester, 'Close');
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Event service: hours verified'), findsOneWidget);
    expect(find.text('Event service: assigned'), findsWidgets);
    expect(find.text('Event service: applied'), findsNothing);
    await tapText(tester, 'Close');
  });
  testWidgets('Employer edits and cancels open shift', (tester) async {
    await tester.pumpWidget(const L3App());
    await tapText(tester, 'Employer');
    await tapText(tester, 'Post shift');
    await fill(tester, ['Service', 'Essen', 'Germany', '012345']);
    await tapText(tester, 'Post');
    await tapText(tester, 'Edit shift');
    await fill(tester, ['Kitchen', 'Dortmund', 'Germany', '012345']);
    await tapText(tester, 'Save shift');
    expect(find.text('Kitchen'), findsOneWidget);
    await tapText(tester, 'Cancel shift');
    expect(find.text('Status: cancelled'), findsOneWidget);
    await tapText(tester, 'Employee');
    expect(find.text('Apply'), findsNothing);
  });
  testWidgets('Empty history and role-specific inbox', (tester) async {
    await tester.pumpWidget(const L3App());
    await tester.tap(find.byTooltip('Work history'));
    await tester.pumpAndSettle();
    expect(find.text('No completed shifts yet.'), findsOneWidget);
    await tapText(tester, 'Close');
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('No notifications yet.'), findsOneWidget);
    await tapText(tester, 'Close');
    await tapText(tester, 'Employer');
    expect(find.byTooltip('Work history'), findsNothing);
  });
  testWidgets('Empty profile is rejected', (tester) async {
    await tester.pumpWidget(const L3App());
    await tapText(tester, 'Create profile');
    await tapText(tester, 'Save profile');
    expect(find.text('Required'), findsNWidgets(4));
  });
}
