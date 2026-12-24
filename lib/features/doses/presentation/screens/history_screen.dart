import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../dashboard/presentation/widgets/today_schedule_section.dart';
import '../../../medications/domain/medication.dart';
import '../providers/dose_providers.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  late DateSpan _span = _lastDays(7);

  static DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  static DateSpan _lastDays(int days) {
    final end = _today;
    return (start: DateTime(end.year, end.month, end.day - days + 1), end: end);
  }

  Future<void> _pick() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(_today.year - 2),
      lastDate: _today,
      initialDateRange: DateTimeRange(start: _span.start, end: _span.end),
    );
    if (picked == null || !mounted) return;
    // The server accepts at most 92 days.
    if (picked.end.difference(picked.start).inDays > 91) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text(HealthStrings.rangeTooLong)));
      return;
    }
    setState(() => _span = (start: picked.start, end: picked.end));
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(doseHistoryProvider(_span));
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(HealthStrings.history, style: text.headlineSmall),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final days in const [7, 30])
                    ChoiceChip(
                      label: Text('$days days'),
                      selected: _span == _lastDays(days),
                      onSelected: (_) =>
                          setState(() => _span = _lastDays(days)),
                    ),
                  TextButton.icon(
                    onPressed: _pick,
                    icon: const Icon(Icons.date_range_rounded),
                    label: Text(
                      '${formatFullDate(_span.start)} – ${formatFullDate(_span.end)}',
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: history.when(
                skipLoadingOnReload: true,
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => ErrorRetryView(
                  message: describeApiError(e),
                  onRetry: () => ref.invalidate(doseHistoryProvider(_span)),
                ),
                data: (list) => list.isEmpty
                    ? const EmptyStateView(
                        icon: Icons.history_rounded,
                        title: HealthStrings.noHistory,
                        message: HealthStrings.noHistoryBody,
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                        itemCount: list.length,
                        itemBuilder: (_, i) {
                          final d = list[i];
                          final newDay =
                              i == 0 ||
                              list[i - 1].scheduledDate != d.scheduledDate;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (newDay && d.scheduledDate != null)
                                SectionHeader(formatLongDate(d.scheduledDate!)),
                              _HistoryTile(dose: d),
                            ],
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.dose});
  final DoseItem dose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final at = dose.recordedAt?.toLocal();
    final day = dose.scheduledDate;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        onTap: day == null
            ? null
            : () => context.push(
                AppRoutes.doseDetailsPath(dose.scheduleId, isoDate(day)),
              ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(dose.medicationName, style: text.titleMedium),
                  Text(
                    '${dose.dosage} · ${formatHhmm(dose.time)}'
                    '${at == null ? '' : ' · recorded ${formatClock(at.hour, at.minute)}'}',
                    style: text.bodySmall?.copyWith(color: AppColors.secondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            DoseStatusChip(status: dose.status),
          ],
        ),
      ),
    );
  }
}
