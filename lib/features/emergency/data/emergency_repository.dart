import '../../../core/network/protected_api.dart';
import '../domain/emergency.dart';

abstract interface class EmergencyRepository {
  Future<List<EmergencyContact>> contacts();

  /// Creates the contact when its id is empty, otherwise updates it.
  Future<void> saveContact(EmergencyContact contact);
  Future<void> deleteContact(String id);
  Future<void> createAlert(Map<String, dynamic> alert);
  Future<({List<AlertRecord> items, int total})> alerts({int offset = 0});
}

class RemoteEmergencyRepository implements EmergencyRepository {
  RemoteEmergencyRepository(this._api);
  final ProtectedApi _api;

  static const contactsPath = '/api/emergency/contacts';
  static const alertsPath = '/api/emergency/alerts';

  @override
  Future<List<EmergencyContact>> contacts() async {
    final json = await _api.get(contactsPath);
    return [
      for (final item in json['items'] as List)
        EmergencyContact.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
  }

  @override
  Future<void> saveContact(EmergencyContact contact) async {
    final body = contact.toJson()..remove('id');
    if (contact.id.isEmpty) {
      await _api.post(contactsPath, body: body);
    } else {
      await _api.put('$contactsPath/${contact.id}', body: body);
    }
  }

  @override
  Future<void> deleteContact(String id) async {
    await _api.delete('$contactsPath/$id');
  }

  @override
  Future<void> createAlert(Map<String, dynamic> alert) async {
    await _api.post(alertsPath, body: alert);
  }

  @override
  Future<({List<AlertRecord> items, int total})> alerts({
    int offset = 0,
  }) async {
    final json = await _api.get(
      alertsPath,
      query: {'limit': 20, 'offset': offset},
    );
    return (
      items: [
        for (final item in json['items'] as List)
          AlertRecord.fromJson(Map<String, dynamic>.from(item as Map)),
      ],
      total: json['total'] as int,
    );
  }
}
