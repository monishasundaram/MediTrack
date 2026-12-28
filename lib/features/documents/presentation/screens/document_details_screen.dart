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
import '../../../medications/presentation/providers/medication_provider.dart';
import '../../domain/document.dart';
import '../providers/document_providers.dart';
import '../widgets/document_widgets.dart';

class DocumentDetailsScreen extends ConsumerStatefulWidget {
  const DocumentDetailsScreen({super.key, required this.documentId});
  final String documentId;

  @override
  ConsumerState<DocumentDetailsScreen> createState() => _DetailsState();
}

class _DetailsState extends ConsumerState<DocumentDetailsScreen> {
  bool _busy = false;

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _download(HealthDocument d) async {
    setState(() => _busy = true);
    try {
      final bytes = await ref.read(documentRepositoryProvider).download(d.id);
      final saved = await ref
          .read(fileAccessProvider)
          .saveCopy(d.fileName, bytes);
      if (mounted && saved) _say(HealthStrings.documentSaved);
    } catch (e) {
      if (mounted) _say(describeApiError(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delete(HealthDocument d) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(HealthStrings.deleteDocument),
        content: const Text(HealthStrings.deleteDocumentBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(HealthStrings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              HealthStrings.delete,
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(documentRepositoryProvider).delete(d.id);
      if (!mounted) return;
      _say(HealthStrings.documentDeleted);
      context.canPop() ? context.pop() : context.go(AppRoutes.healthRecords);
      // Not this document's own provider: refetching it would only 404.
      ref.invalidate(documentSummaryProvider);
      ref.invalidate(documentsProvider);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _say(describeApiError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final document = ref.watch(documentProvider(widget.documentId));
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(HealthStrings.documentDetails, style: text.headlineSmall),
      ),
      body: SafeArea(
        child: document.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorRetryView(
            message: describeApiError(e),
            onRetry: () => ref.invalidate(documentProvider(widget.documentId)),
          ),
          data: (d) {
            final medicines = ref.watch(medicationsProvider).value ?? const [];
            final linked = medicines
                .where((m) => m.id == d.medicationId)
                .map((m) => m.name)
                .firstOrNull;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                Text(d.title, style: text.headlineSmall),
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Category: ${d.category.label}'),
                      Text(
                        'Uploaded: ${formatDateTime(d.uploadedAt.toLocal())}',
                      ),
                      Text(
                        'File: ${d.fileName} (${formatFileSize(d.fileSize)})',
                      ),
                      if (d.medicationId != null)
                        Text(
                          'Medicine: ${linked ?? 'linked (not in your active list)'}',
                        ),
                      if (d.description != null) ...[
                        const SizedBox(height: 8),
                        Text(d.description!),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () => context.push(AppRoutes.documentPreviewPath(d.id)),
                  icon: const Icon(Icons.visibility_outlined),
                  label: const Text(HealthStrings.preview),
                ),
                if (d.category == DocumentCategory.prescription) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => context.push(
                              '${AppRoutes.medicineSearch}?documentId=${d.id}',
                            ),
                    icon: const Icon(Icons.document_scanner_outlined),
                    label: const Text('Review prescription with OCR'),
                  ),
                ],
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _busy ? null : () => _download(d),
                  icon: const Icon(Icons.download_rounded),
                  label: const Text(HealthStrings.download),
                ),
                TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () => context.push(AppRoutes.editDocumentPath(d.id)),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text(HealthStrings.editDocument),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: AppColors.error),
                  onPressed: _busy ? null : () => _delete(d),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text(HealthStrings.deleteDocument),
                ),
                if (_busy) const LinearProgressIndicator(),
              ],
            );
          },
        ),
      ),
    );
  }
}
