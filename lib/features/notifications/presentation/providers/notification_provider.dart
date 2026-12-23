import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/no_retry.dart';

import '../../../authentication/presentation/providers/protected_api_provider.dart';
import '../../data/remote_notification_repository.dart';
import '../../domain/app_notification.dart';
import '../../domain/notification_repository.dart';

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => RemoteNotificationRepository(ref.watch(protectedApiProvider)),
);

final notificationFeedProvider = FutureProvider.autoDispose<NotificationFeed>(
  (ref) => ref.watch(notificationRepositoryProvider).list(),
  retry: noRetry,
);
