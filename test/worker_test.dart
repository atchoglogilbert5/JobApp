import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:job_app/main.dart';
import 'package:job_app/jobs.dart';
import 'package:job_app/other_app.dart';

void main() {
  final tomorrow = DateTime.now().add(const Duration(days: 1));
  final job = Job('a', 'Shop assistant', 'Corner Market', 'Berlin',
      'Help our customers', tomorrow);
  test('Only future open shifts are shown', () {
    final fields = {
      'title': job.title,
      'company': job.company,
      'location': job.location,
      'status': 'open',
      'startsAt': Timestamp.fromDate(tomorrow)
    };
    expect(Job.read('a', fields)!.id, 'a');
    expect(Job.read('a', {...fields, 'status': 'closed'}), isNull);
    expect(Job.read('a', {...fields, 'startsAt': Timestamp(100, 0)}), isNull);
  });
  testWidgets('Empty shifts and pure black theme', (t) async {
    SharedPreferences.setMockInitialValues({'night': true});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(JobApp(prefs: prefs, fetch: () async => []));
    await t.pumpAndSettle();

    await t.pumpAndSettle();
    expect(find.text('Quick Shifts'), findsOneWidget);
    expect(find.text('No shifts yet'), findsOneWidget);
    final theme = Theme.of(t.element(find.text('Quick Shifts')));
    expect(theme.scaffoldBackgroundColor, Colors.black);
    expect(theme.colorScheme.surface, Colors.black);
  });
  testWidgets('Worker opens settings, views details and keeps dark mode',
      (t) async {
    await t.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => t.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(JobApp(prefs: prefs, fetch: () async => [job]));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('JobApp'), findsNothing);
    expect(find.text('Log in'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Dark mode'), findsNothing);
    await t.tap(find.text('Settings'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dark mode'));
    await t.pumpAndSettle();
    expect(prefs.getBool('night'), true);
    await t.tap(find.text('Log in'));
    await t.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(FilledButton)),
        findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    await t.tap(find.text('Continue with email'));
    await t.pumpAndSettle();
    expect(find.text('Password'), findsOneWidget);
    await t.tap(find.text('Create account'));
    await t.pumpAndSettle();
    expect(find.text('Use existing account'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    await t.tap(find.text('Schedule'));
    await t.pumpAndSettle();
    expect(find.text('Log in to view your schedule.'), findsOneWidget);
    await t.tap(find.text('Profile'));
    await t.pumpAndSettle();
    expect(find.text('Your profile'), findsOneWidget);
    await t.tap(find.text('Shifts'));

    await t.pumpAndSettle();
    expect(find.text('Employer'), findsNothing);

    await t.tap(find.text(job.title));
    await t.pumpAndSettle();
    expect(find.text('Accept shift'), findsOneWidget);
  });
  testWidgets('OtherApp opens only the employer dashboard', (t) async {
    await t.pumpWidget(const OtherApp());
    expect(find.text('Employer dashboard'), findsOneWidget);
    expect(find.text('Employee'), findsNothing);
  });
}
