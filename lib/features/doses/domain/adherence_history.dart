import '../../dashboard/domain/dashboard_summary.dart';

class DayAdherence {
  const DayAdherence({required this.date, required this.adherence});
  final DateTime date;
  final Adherence adherence;
}

class AdherenceHistory {
  const AdherenceHistory({required this.summary, required this.days});
  final Adherence summary;
  final List<DayAdherence> days;

  factory AdherenceHistory.fromJson(Map<String, dynamic> j) {
    Map<String, dynamic> m(Object? e) => Map<String, dynamic>.from(e as Map);
    return AdherenceHistory(
      summary: Adherence.fromJson(m(j['summary'])),
      days: [
        for (final e in j['items'] as List)
          DayAdherence(
            date: DateTime.parse(m(e)['date'] as String),
            adherence: Adherence.fromJson(m(e)),
          ),
      ],
    );
  }
}
