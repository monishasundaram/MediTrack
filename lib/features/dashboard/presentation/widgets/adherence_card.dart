import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_card.dart';
import '../../domain/dashboard_summary.dart';

/// "Today's progress": one compact card.
/// Scheduled = all doses due today, Completed = taken, Remaining = still
/// pending. Missed / skipped doses are listed on a small line so the numbers
/// always add up (scheduled = completed + remaining + missed + skipped).
class AdherenceCard extends StatelessWidget {
  const AdherenceCard({super.key, required this.adherence});
  final Adherence adherence;

  @override
  Widget build(BuildContext context) {
    final a = adherence;
    if (a.total == 0) return const _EmptyProgress();

    final text = Theme.of(context).textTheme;
    final onPrimary = text.bodyMedium?.copyWith(color: AppColors.surface);
    final extras = [
      '${a.missed} missed',
      if (a.skipped > 0) '${a.skipped} skipped',
    ];

    return Semantics(
      container: true,
      label:
          '${HealthStrings.todaysProgress}: ${a.taken} of ${a.total} doses taken',
      child: AppCard(
        color: AppColors.primary,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              HealthStrings.todaysProgress,
              style: onPrimary?.copyWith(
                color: AppColors.accent,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${a.percent}%',
                  style: text.headlineMedium?.copyWith(
                    color: AppColors.surface,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${a.taken} of ${a.total} doses taken',
                      style: onPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: a.percent / 100,
                minHeight: 8,
                backgroundColor: AppColors.surface.withValues(alpha: 0.2),
                valueColor: const AlwaysStoppedAnimation(AppColors.accent),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: _Stat(HealthStrings.statScheduled, a.total)),
                Expanded(child: _Stat(HealthStrings.statCompleted, a.taken)),
                Expanded(child: _Stat(HealthStrings.statRemaining, a.pending)),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              extras.join(' · '),
              style: text.bodySmall?.copyWith(color: AppColors.accent),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.count);
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      label: '$label: $count',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$count',
            style: text.titleLarge?.copyWith(
              color: AppColors.surface,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(label, style: text.bodySmall?.copyWith(color: AppColors.accent)),
        ],
      ),
    );
  }
}

/// New user (or nothing due today): no percentage, so nothing misleading.
class _EmptyProgress extends StatelessWidget {
  const _EmptyProgress();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      label: HealthStrings.nothingScheduled,
      child: AppCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.trending_up_rounded,
                color: AppColors.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    HealthStrings.todaysProgress,
                    style: text.bodySmall?.copyWith(color: AppColors.secondary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    HealthStrings.nothingScheduled,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    HealthStrings.progressEmptyBody,
                    style: text.bodySmall?.copyWith(color: AppColors.secondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
