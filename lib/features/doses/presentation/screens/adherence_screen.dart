import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/adherence_history.dart';
import '../providers/dose_providers.dart';
import '../widgets/dose_widgets.dart';

class AdherenceScreen extends ConsumerStatefulWidget {
  const AdherenceScreen({super.key});

  @override
  ConsumerState<AdherenceScreen> createState() => _AdherenceScreenState();
}

class _AdherenceScreenState extends ConsumerState<AdherenceScreen> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(adherenceHistoryProvider(_days));

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          HealthStrings.adherence,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('Today')),
                ButtonSegment(value: 7, label: Text('7 days')),
                ButtonSegment(value: 30, label: Text('30 days')),
              ],
              selected: {_days},
              onSelectionChanged: (s) => setState(() => _days = s.first),
            ),
            const SizedBox(height: 16),
            ...history.when(
              skipLoadingOnReload: true,
              loading: () => const [Center(child: CircularProgressIndicator())],
              error: (e, _) => [
                ErrorRetryView(
                  message: describeApiError(e),
                  onRetry: () =>
                      ref.invalidate(adherenceHistoryProvider(_days)),
                ),
              ],
              data: (h) => _content(context, h),
            ),
            const TrackingNotice(),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, AdherenceHistory h) {
    final text = Theme.of(context).textTheme;
    final a = h.summary;
    final known = a.taken + a.skipped + a.missed;
    if (known == 0) {
      return const [
        EmptyStateView(
          icon: Icons.insights_rounded,
          title: HealthStrings.noHistory,
          message: HealthStrings.noHistoryBody,
        ),
      ];
    }
    return [
      AppCard(
        child: Column(
          children: [
            Text('${a.percent}%', style: text.headlineMedium),
            Text(
              '${a.taken} of $known recorded or missed doses taken',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _count(context, 'Completed', a.taken),
                _count(context, 'Skipped', a.skipped),
                _count(context, 'Missed', a.missed),
              ],
            ),
          ],
        ),
      ),
      const SectionHeader('By day'),
      for (final day in h.days.reversed)
        if (day.adherence.total > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${formatShortDate(day.date)}  ·  '
                  '${day.adherence.taken}/${day.adherence.total} taken'
                  '  ·  ${day.adherence.percent}%',
                ),
                const SizedBox(height: 4),
                LinearProgressIndicator(
                  value: day.adherence.percent / 100,
                  minHeight: 8,
                  backgroundColor: AppColors.accent,
                  valueColor: const AlwaysStoppedAnimation(AppColors.primary),
                ),
              ],
            ),
          ),
    ];
  }

  Widget _count(BuildContext context, String label, int value) => Column(
    children: [
      Text('$value', style: Theme.of(context).textTheme.titleLarge),
      Text(label),
    ],
  );
}
