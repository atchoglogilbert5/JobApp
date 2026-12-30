import 'package:flutter_test/flutter_test.dart';
import 'package:job_app/marketplace.dart';

void main() {
  final at = DateTime.utc(2026, 12, 28, 8);
  Shift accepted() =>
      Shift('Cook', 'Bonn', 'Germany', '000', hourlyRateCents: 1500)
        ..apply('A')
        ..assign('A')
        ..status = ShiftStatus.accepted;
  test('Agreement needs both signatures', () {
    final s = accepted();
    expect(s.sign(false), isTrue);
    expect(s.sign(false), isFalse);
    expect(s.signed, isFalse);
    expect(s.sign(true), isTrue);
    expect(s.signed, isTrue);
  });
  test('Signed shifts remain after starting work', () {
    final s = accepted()
      ..sign(true)
      ..sign(false);
    expect(s.upcoming, isTrue);
    s.clock(at);
    expect(s.upcoming, isFalse);
    expect(s.signed, isTrue);
  });
  test('Company clock records source and blocks reversed times', () {
    final s = accepted();
    expect(s.clock(at, company: true), isTrue);
    expect(s.clock(at.subtract(const Duration(minutes: 1))), isFalse);
    expect(s.clock(at.add(const Duration(hours: 2)), company: true), isTrue);
    expect(s.clockSources, ['Company', 'Company']);
    expect(s.clock(at), isFalse);
  });
  test('Worker submits completed hours once', () {
    final s = accepted()..clock(at);
    expect(s.submitHours(), isFalse);
    s.clock(at.add(const Duration(minutes: 90)));
    expect(s.submitHours(), isTrue);
    expect(s.submitHours(), isFalse);
  });
  test('Payment review requires submission and calculates gross', () {
    final s = accepted()
      ..clock(at)
      ..clock(at.add(const Duration(minutes: 90)));
    expect(s.agree(), isFalse);
    s.submitHours();
    expect(s.agree(), isTrue);
    expect(s.paymentReview, isTrue);
    expect(s.grossEstimateCents, 2250);
    expect(s.agree(), isFalse);
  });
}
