import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../documents/presentation/providers/document_providers.dart';
import '../../../documents/presentation/widgets/document_widgets.dart';
import 'dashboard_navigation.dart';

/// My Medicines and Health Records, with the saved document count and the
/// latest uploads from the server.
class HealthOverviewSection extends ConsumerWidget {
  const HealthOverviewSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final documents = ref.watch(documentSummaryProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(HealthStrings.healthOverview),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _OverviewCard(
                  icon: Icons.medication_rounded,
                  title: HealthStrings.myMedicines,
                  subtitle: HealthStrings.myMedicinesHint,
                  onTap: () => openMedicinesTab(context),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _OverviewCard(
                  icon: Icons.folder_open_rounded,
                  title: HealthStrings.healthRecords,
                  subtitle: documents == null
                      ? HealthStrings.healthRecordsHint
                      : '${documents.total} saved ${documents.total == 1 ? 'document' : 'documents'}',
                  onTap: () => context.push(AppRoutes.healthRecords),
                ),
              ),
            ],
          ),
        ),
        if (documents != null && documents.recent.isNotEmpty) ...[
          SectionHeader(
            HealthStrings.recentUploads,
            actionLabel: HealthStrings.allDocuments,
            onAction: () => context.push(AppRoutes.documentList),
          ),
          for (final d in documents.recent)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DocumentTile(document: d),
            ),
        ],
      ],
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: '$title. $subtitle',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.accent),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 24, color: AppColors.secondary),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: text.bodySmall?.copyWith(color: AppColors.secondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
