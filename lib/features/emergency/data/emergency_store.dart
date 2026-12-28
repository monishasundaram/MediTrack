import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/emergency.dart';

/// Phone copy of what SOS needs when the server is slow or unreachable.
/// Everything is keyed by account, so one user never sees another's contacts.
abstract interface class EmergencyStore {
  /// Null when nothing has been cached yet.
  Future<List<EmergencyContact>?> readContacts(String account);
  Future<void> writeContacts(String account, List<EmergencyContact> contacts);
  Future<String?> readName(String account);
  Future<void> writeName(String account, String name);

  /// History records that have not reached the server yet.
  Future<List<Map<String, dynamic>>> readPending(String account);
  Future<void> writePending(String account, List<Map<String, dynamic>> items);
  Future<void> clearAll();
}

/// Uses the platform keystore, like the sign-in token.
class SecureEmergencyStore implements EmergencyStore {
  SecureEmergencyStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _prefix = 'emergency_';

  Future<Object?> _read(String key) async {
    final raw = await _storage.read(key: '$_prefix$key');
    return raw == null ? null : jsonDecode(raw);
  }

  Future<void> _write(String key, Object value) =>
      _storage.write(key: '$_prefix$key', value: jsonEncode(value));

  @override
  Future<List<EmergencyContact>?> readContacts(String account) async {
    final data = await _read('contacts_$account');
    if (data is! List) return null;
    return [
      for (final item in data)
        EmergencyContact.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
  }

  @override
  Future<void> writeContacts(String account, List<EmergencyContact> contacts) =>
      _write('contacts_$account', [for (final c in contacts) c.toJson()]);

  @override
  Future<String?> readName(String account) async =>
      await _read('name_$account') as String?;

  @override
  Future<void> writeName(String account, String name) =>
      _write('name_$account', name);

  @override
  Future<List<Map<String, dynamic>>> readPending(String account) async {
    final data = await _read('pending_$account');
    if (data is! List) return [];
    return [for (final item in data) Map<String, dynamic>.from(item as Map)];
  }

  @override
  Future<void> writePending(String account, List<Map<String, dynamic>> items) =>
      _write('pending_$account', items);

  @override
  Future<void> clearAll() async {
    final all = await _storage.readAll();
    for (final key in all.keys.where((k) => k.startsWith(_prefix))) {
      await _storage.delete(key: key);
    }
  }
}
