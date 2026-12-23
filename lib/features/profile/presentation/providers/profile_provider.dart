import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/no_retry.dart';

import '../../../authentication/presentation/providers/protected_api_provider.dart';
import '../../data/remote_profile_repository.dart';
import '../../domain/profile_repository.dart';
import '../../domain/user_profile.dart';

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => RemoteProfileRepository(ref.watch(protectedApiProvider)),
);

final userProfileProvider = FutureProvider.autoDispose<UserProfile>(
  (ref) => ref.watch(profileRepositoryProvider).me(),
  retry: noRetry,
);
