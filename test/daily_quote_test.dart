import 'package:flutter_test/flutter_test.dart';
import 'package:meditrack/features/welcome/domain/daily_quote.dart';

void main() {
  // 2026-12-14 is a Monday ... 2026-12-20 is a Sunday.
  test('each weekday maps to its own quote (Mon=1 ... Sun=7)', () {
    const expected = [
      'A healthier week begins with one small step.',
      'Consistency turns small actions into lasting care.',
      'Your health deserves your attention every day.',
      'Taking care of yourself is an investment in tomorrow.',
      'Every healthy choice is a step forward.',
      'Give your body the care and kindness it deserves.',
      'Rest, recharge and make your wellbeing a priority.',
    ];
    for (var i = 0; i < 7; i++) {
      final date = DateTime(2026, 12, 14 + i);
      expect(date.weekday, i + 1);
      expect(DailyQuotes.forDate(date).text, expected[i]);
    }
  });

  test('same calendar day always gives the same quote', () {
    final a = DailyQuotes.forDate(DateTime(2026, 12, 17, 0, 1));
    final b = DailyQuotes.forDate(DateTime(2026, 12, 17, 23, 59));
    expect(a.text, b.text);
  });
}
