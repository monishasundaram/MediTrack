class DailyQuote {
  const DailyQuote({required this.dayLabel, required this.text});

  final String dayLabel; // e.g. "Monday inspiration"
  final String text;
}

abstract final class DailyQuotes {
  static const List<DailyQuote> _week = [
    DailyQuote(
      dayLabel: 'Monday inspiration',
      text: 'A healthier week begins with one small step.',
    ),
    DailyQuote(
      dayLabel: 'Tuesday inspiration',
      text: 'Consistency turns small actions into lasting care.',
    ),
    DailyQuote(
      dayLabel: 'Wednesday inspiration',
      text: 'Your health deserves your attention every day.',
    ),
    DailyQuote(
      dayLabel: 'Thursday inspiration',
      text: 'Taking care of yourself is an investment in tomorrow.',
    ),
    DailyQuote(
      dayLabel: 'Friday inspiration',
      text: 'Every healthy choice is a step forward.',
    ),
    DailyQuote(
      dayLabel: 'Saturday inspiration',
      text: 'Give your body the care and kindness it deserves.',
    ),
    DailyQuote(
      dayLabel: 'Sunday inspiration',
      text: 'Rest, recharge and make your wellbeing a priority.',
    ),
  ];

  /// DateTime.weekday: Monday = 1 ... Sunday = 7, so index = weekday - 1.
  /// Deterministic: the same date always yields the same quote.
  static DailyQuote forDate(DateTime date) => _week[date.weekday - 1];
}
