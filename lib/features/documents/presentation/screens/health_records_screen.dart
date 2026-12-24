import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../providers/document_providers.dart';
import '../widgets/document_widgets.dart';

class HealthRecordsScreen extends ConsumerWidget {
  const HealthRecordsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(documentSummaryProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(HealthStrings.healthRecords, style: text.headlineSmall),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.uploadDocument),
        icon: const Icon(Icons.upload_file_rounded),
        label: const Text(HealthStrings.uploadDocument),
      ),
      body: SafeArea(
        child: summary.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorRetryView(
            message: describeApiError(e),
            onRetry: () => ref.invalidate(documentSummaryProvider),
          ),
          data: (s) => RefreshIndicator(
            onRefresh: () => ref.refresh(documentSummaryProvider.future),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
              children: s.total == 0
                  ? const [
                      EmptyStateView(
                        icon: Icons.folder_open_rounded,
                        title: HealthStrings.noDocuments,
                        message: HealthStrings.noDocumentsBody,
                      ),
                    ]
                  : [
                      Text('${s.total} saved', style: text.titleLarge),
                      const SizedBox(height: 12),
                      for (final entry in s.byCategory.entries)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: AppCard(
                            onTap: () => context.push(
                              AppRoutes.documentListPath(entry.key.wire),
                            ),
                            child: Row(
                              children: [
                                Expanded(child: Text(entry.key.label)),
                                Text(
                                  '${entry.value}',
                                  style: text.titleMedium?.copyWith(
                                    color: AppColors.secondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      SectionHeader(
                        HealthStrings.recentUploads,
                        actionLabel: HealthStrings.allDocuments,
                        onAction: () => context.push(AppRoutes.documentList),
                      ),
                      for (final d in s.recent)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: DocumentTile(document: d),
                        ),
                    ],
            ),
          ),
        ),
      ),
    );
  }
}
