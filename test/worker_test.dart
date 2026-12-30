import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:job_app/main.dart';
import 'package:job_app/jobs.dart';
import 'package:job_app/other_app.dart';

void main() {
  final job = Job(
      'Shop assistant',
      'Corner Market',
      'Berlin',
      'Help our customers',
      'https://www.arbeitnow.com/jobs/a',
      false,
      1700000000);
  test('Saved listings preserve their IDs and reject external redirects', () {
    expect(Job.read(job.toMap())!.id, job.id);
    expect(Job.read({...job.toMap(), 'url': 'https://example.com/jobs/a'}),
        isNull);
    expect(job.matches('berlin shop', false), isTrue);
    expect(job.matches('', true), isFalse);
  });
  testWidgets('Worker opens jobs, searches, views details and keeps dark mode',
      (t) async {
    await t.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => t.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(JobApp(prefs: prefs, fetch: () async => [job]));
    await t.pumpAndSettle();
    expect(find.text('Log in to JobApp'), findsOneWidget);
    await t.tap(find.text('Browse jobs as guest'));
    await t.pumpAndSettle();
    expect(find.text('Employer'), findsNothing);
    await t.tap(find.byTooltip('Dark mode'));
    await t.pumpAndSettle();
    expect(prefs.getBool('night'), true);
    await t.enterText(find.byType(TextField), 'Bonn');
    await t.pumpAndSettle();
    expect(find.text(job.title), findsNothing);
    await t.enterText(find.byType(TextField), 'Berlin');
    await t.pumpAndSettle();
    await t.tap(find.text(job.title));
    await t.pumpAndSettle();
    expect(find.text('Apply on Arbeitnow'), findsOneWidget);
  });
  testWidgets('OtherApp opens only the employer dashboard', (t) async {
    await t.pumpWidget(const OtherApp());
    expect(find.text('Employer dashboard'), findsOneWidget);
    expect(find.text('Employee'), findsNothing);
  });
}
