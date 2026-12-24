import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../authentication/presentation/providers/protected_api_provider.dart';
import '../../data/family_repository.dart';

final familyRepositoryProvider = Provider<FamilyRepository>(
  (ref) => FamilyRepository(ref.watch(protectedApiProvider)),
);

final familyCirclesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>(
      (ref) => ref.watch(familyRepositoryProvider).circles(),
    );

final familyMembersProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>(
      (ref, circleId) => ref.watch(familyRepositoryProvider).members(circleId),
    );

final familyInvitationsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>(
      (ref, circleId) =>
          ref.watch(familyRepositoryProvider).invitations(circleId),
    );

final familyPendingInvitationsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>(
      (ref) => ref.watch(familyRepositoryProvider).pendingInvitations(),
    );

final familyDependentsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>(
      (ref, circleId) =>
          ref.watch(familyRepositoryProvider).dependents(circleId),
    );

final familySharedMedicationsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>(
      (ref, circleId) =>
          ref.watch(familyRepositoryProvider).sharedMedications(circleId),
    );

final familySharedAppointmentsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>(
      (ref, circleId) =>
          ref.watch(familyRepositoryProvider).sharedAppointments(circleId),
    );

final familySharedAdherenceProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>(
      (ref, circleId) =>
          ref.watch(familyRepositoryProvider).sharedAdherence(circleId),
    );

final familySharedDocumentsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>(
      (ref, circleId) =>
          ref.watch(familyRepositoryProvider).sharedDocuments(circleId),
    );
