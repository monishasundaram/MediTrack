import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../domain/dashboard_summary.dart';

class DashboardHeader extends StatelessWidget {
  const DashboardHeader({super.key, required this.summary});
  final DashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = firstName(summary.userName);
    final unread = summary.unreadNotifications;

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  '${greetingFor(DateTime.now())}, $name',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.headlineSmall,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                formatLongDate(summary.date),
                style: text.bodyMedium?.copyWith(color: AppColors.secondary),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              tooltip: unread > 0
                  ? '${HealthStrings.notifications}, $unread unread'
                  : HealthStrings.notifications,
              onPressed: () => context.push(AppRoutes.notifications),
              icon: const Icon(Icons.notifications_none_rounded, size: 28),
            ),
            if (unread > 0)
              Positioned(
                right: 6,
                top: 6,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    constraints: const BoxConstraints(minWidth: 18),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      unread > 9 ? '9+' : '$unread',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.surface,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        Semantics(
          button: true,
          label: HealthStrings.profile,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => context.go(AppRoutes.profile),
            child: CircleAvatar(
              radius: 22,
              backgroundColor: AppColors.accent,
              child: Text(
                name.isEmpty ? '?' : name[0].toUpperCase(),
                style: text.titleMedium?.copyWith(color: AppColors.primary),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
