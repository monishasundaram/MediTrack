import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../dashboard/presentation/providers/dashboard_provider.dart';
import '../../domain/app_notification.dart';
import '../providers/notification_provider.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() action,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      refreshHealthData(ref); // also refreshes the unread badge on Home
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(describeApiError(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(notificationFeedProvider);
    final repo = ref.read(notificationRepositoryProvider);
    final unread = feed.value?.unreadCount ?? 0;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          HealthStrings.notifications,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        actions: [
          if (unread > 0)
            TextButton(
              onPressed: () => _run(context, ref, repo.markAllRead),
              child: const Text(HealthStrings.markAllRead),
            ),
        ],
      ),
      body: SafeArea(
        child: feed.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorRetryView(
            message: describeApiError(e),
            onRetry: () => ref.invalidate(notificationFeedProvider),
          ),
          data: (f) => f.items.isEmpty
              ? const EmptyStateView(
                  icon: Icons.notifications_none_rounded,
                  title: HealthStrings.noNotifications,
                  message: HealthStrings.noNotificationsBody,
                )
              : RefreshIndicator(
                  onRefresh: () => ref.refresh(notificationFeedProvider.future),
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                    itemCount: f.items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) => _NotificationTile(
                      item: f.items[i],
                      onTap: () {
                        if (!f.items[i].isRead) {
                          _run(
                            context,
                            ref,
                            () => repo.markRead(f.items[i].id),
                          );
                        }
                      },
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item, required this.onTap});
  final AppNotification item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final icon = item.kind == 'low_stock'
        ? Icons.warning_amber_rounded
        : item.kind == 'appointment'
        ? Icons.event_rounded
        : Icons.notifications_rounded;
    return AppCard(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            color: item.isRead ? AppColors.secondary : AppColors.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: text.titleMedium?.copyWith(
                    fontWeight: item.isRead ? FontWeight.w400 : FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(item.body, style: text.bodySmall),
                const SizedBox(height: 4),
                Text(
                  formatDateTime(item.createdAt),
                  style: text.bodySmall?.copyWith(color: AppColors.secondary),
                ),
              ],
            ),
          ),
          if (!item.isRead)
            Container(
              margin: const EdgeInsets.only(top: 6, left: 8),
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
            ),
        ],
      ),
    );
  }
}
