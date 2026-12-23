import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/network/protected_api.dart';
import 'auth_provider.dart';

/// The one gateway every signed-in feature uses to reach the backend.
final protectedApiProvider = Provider<ProtectedApi>(
  (ref) => ProtectedApi(
    api: ref.watch(apiClientProvider),
    readToken: () async =>
        (await ref.read(sessionStorageProvider).read())?.accessToken,
    onUnauthorized: () =>
        ref.read(authControllerProvider.notifier).expireSession(),
  ),
);
