import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/network/no_retry.dart';
import '../../../authentication/presentation/providers/auth_provider.dart';
import '../../../authentication/presentation/providers/protected_api_provider.dart';
import '../../../profile/presentation/providers/profile_provider.dart';
import '../../data/device_services.dart';
import '../../data/emergency_repository.dart';
import '../../data/emergency_store.dart';
import '../../domain/emergency.dart';

final emergencyRepositoryProvider = Provider<EmergencyRepository>(
  (ref) => RemoteEmergencyRepository(ref.watch(protectedApiProvider)),
);

final emergencyStoreProvider = Provider<EmergencyStore>(
  (_) => SecureEmergencyStore(),
);

final locationServiceProvider = Provider<LocationService>(
  (_) => GeolocatorLocationService(),
);

final deviceLauncherProvider = Provider<Future<bool> Function(Uri)>(
  (_) => openOnDevice,
);

Future<String?> _account(Ref ref) async =>
    (await ref.read(sessionStorageProvider).read())?.accountId;

/// Cache failures must never block an emergency action.
Future<T?> _quietly<T>(Future<T?> Function() action) async {
  try {
    return await action();
  } catch (_) {
    return null;
  }
}

/// Shows the cached list at once, then refreshes it from the server.
class EmergencyContactsController
    extends AsyncNotifier<List<EmergencyContact>> {
  @override
  Future<List<EmergencyContact>> build() async {
    final store = ref.read(emergencyStoreProvider);
    final account = await _account(ref);
    final cached = account == null
        ? null
        : await _quietly(() => store.readContacts(account));
    if (cached == null) return _fetch();
    Future(() async {
      try {
        await refresh();
      } catch (_) {
        // Offline: the cached list stays.
      }
    });
    return cached;
  }

  Future<List<EmergencyContact>> _fetch() async {
    final repository = ref.read(emergencyRepositoryProvider);
    final store = ref.read(emergencyStoreProvider);
    final account = await _account(ref);
    final contacts = await repository.contacts();
    if (account != null) {
      await _quietly(() => store.writeContacts(account, contacts));
    }
    return contacts;
  }

  Future<void> refresh() async {
    if (!ref.mounted) return;
    final contacts = await _fetch();
    if (ref.mounted) state = AsyncData(contacts);
  }

  Future<void> save(EmergencyContact contact) async {
    await ref.read(emergencyRepositoryProvider).saveContact(contact);
    await _reload();
  }

  Future<void> remove(String id) async {
    await ref.read(emergencyRepositoryProvider).deleteContact(id);
    await _reload();
  }

  /// The change is already saved, so a failed reload is not a failed save.
  Future<void> _reload() async {
    try {
      await refresh();
    } catch (_) {
      if (ref.mounted) ref.invalidateSelf();
    }
  }
}

final emergencyContactsProvider =
    AsyncNotifierProvider.autoDispose<
      EmergencyContactsController,
      List<EmergencyContact>
    >(EmergencyContactsController.new, retry: noRetry);

final senderNameProvider = FutureProvider.autoDispose<String>((ref) async {
  final store = ref.read(emergencyStoreProvider);
  final profiles = ref.read(profileRepositoryProvider);
  final account = await _account(ref);
  if (account != null) {
    final cached = await _quietly(() => store.readName(account));
    if (cached != null) return cached;
  }
  final name = (await _quietly(() async => (await profiles.me()).fullName));
  if (name != null && account != null) {
    await _quietly(() => store.writeName(account, name));
  }
  return name ?? '';
}, retry: noRetry);

/// Saves history after the phone action, keeping it for later when offline.
class AlertRecorder {
  AlertRecorder(this._ref);
  final Ref _ref;
  Future<void> _queue = Future.value();

  Future<void> record(AlertRecord alert) => _enqueue(alert.toJson());

  Future<void> flush() => _enqueue(null);

  /// One job at a time, so two records never overwrite each other.
  Future<void> _enqueue(Map<String, dynamic>? alert) =>
      _queue = _queue.then((_) async {
        try {
          await _sync(alert);
        } catch (_) {
          // History is secondary. It must never surface during an emergency.
        }
      });

  Future<void> _sync(Map<String, dynamic>? alert) async {
    final store = _ref.read(emergencyStoreProvider);
    final repository = _ref.read(emergencyRepositoryProvider);
    final account = await _account(_ref);
    if (account == null) return;
    final pending = await store.readPending(account);
    if (alert != null) {
      pending.add(alert);
      if (pending.length > 20) pending.removeAt(0);
      await store.writePending(account, pending);
    }
    while (pending.isNotEmpty) {
      try {
        await repository.createAlert(pending.first);
      } on ApiException catch (e) {
        // A record the server rejects as invalid would block the queue.
        if (e.statusCode != 422) return;
      }
      pending.removeAt(0);
      await store.writePending(account, pending);
    }
  }
}

final alertRecorderProvider = Provider<AlertRecorder>(AlertRecorder.new);
