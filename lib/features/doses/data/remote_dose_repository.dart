import '../../../core/network/protected_api.dart';
import '../../../core/utils/date_format.dart';
import '../../medications/domain/medication.dart';
import '../domain/adherence_history.dart';
import '../domain/dose_repository.dart';

class RemoteDoseRepository implements DoseRepository {
  RemoteDoseRepository(this._api);
  final ProtectedApi _api;

  static const _base = '/api/medications';

  static Map<String, dynamic> _map(Object? e) =>
      Map<String, dynamic>.from(e as Map);

  static List<DoseItem> _doses(Map<String, dynamic> json) => [
    for (final e in json['items'] as List) DoseItem.fromJson(_map(e)),
  ];

  @override
  Future<List<DoseItem>> today() async =>
      _doses(await _api.get('$_base/today'));

  @override
  Future<List<DoseItem>> upcoming({required int hours}) async =>
      _doses(await _api.get('$_base/doses/upcoming', query: {'hours': hours}));

  @override
  Future<List<DoseItem>> history({
    required DateTime start,
    required DateTime end,
  }) async => _doses(
    await _api.get(
      '$_base/doses/history',
      query: {'start': isoDate(start), 'end': isoDate(end)},
    ),
  );

  @override
  Future<AdherenceHistory> adherence({required int days}) async =>
      AdherenceHistory.fromJson(
        await _api.get('$_base/adherence', query: {'days': days}),
      );

  @override
  Future<void> snooze(String scheduleId, int minutes) async {
    await _api.post(
      '$_base/doses/$scheduleId/snooze',
      body: {'minutes': minutes},
    );
  }

  @override
  Future<List<Medication>> pausedMedicines() async {
    final json = await _api.get(_base, query: {'include_inactive': true});
    return [
      for (final e in json['items'] as List)
        if (_map(e)['is_active'] == false) Medication.fromJson(_map(e)),
    ];
  }

  @override
  Future<void> setActive(String medicationId, bool active) async {
    await _api.post(
      '$_base/$medicationId/${active ? 'activate' : 'deactivate'}',
    );
  }
}
