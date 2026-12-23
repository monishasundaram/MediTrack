import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/no_retry.dart';

import '../../../authentication/presentation/providers/protected_api_provider.dart';
import '../../data/remote_medication_repository.dart';
import '../../domain/medication.dart';
import '../../domain/medication_repository.dart';

final medicationRepositoryProvider = Provider<MedicationRepository>(
  (ref) => RemoteMedicationRepository(ref.watch(protectedApiProvider)),
);

/// Auto-disposed: leaving the signed-in area (logout) discards the cache, so
/// the next account never sees the previous account's medicines.
final medicationsProvider = FutureProvider.autoDispose<List<Medication>>(
  (ref) => ref.watch(medicationRepositoryProvider).list(),
  retry: noRetry,
);

final medicineDetailsProvider =
    FutureProvider.autoDispose.family<Medication, String>(
  (ref, id) => ref.watch(medicationRepositoryProvider).get(id),
  retry: noRetry,
);
