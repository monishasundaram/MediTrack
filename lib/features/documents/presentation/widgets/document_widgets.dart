import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfx/pdfx.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../medications/presentation/providers/medication_provider.dart';
import '../../domain/document.dart';

String formatFileSize(int bytes) => bytes < 1024 * 1024
    ? '${(bytes / 1024).ceil()} KB'
    : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

class DocumentTile extends StatelessWidget {
  const DocumentTile({super.key, required this.document});
  final HealthDocument document;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final d = document;
    return AppCard(
      onTap: () => context.push(AppRoutes.documentPath(d.id)),
      child: Row(
        children: [
          Icon(
            d.isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
            color: AppColors.primary,
            semanticLabel: d.isPdf ? 'PDF' : 'Image',
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleMedium,
                ),
                Text(
                  '${d.category.label} · ${formatFullDate(d.uploadedAt.toLocal())}',
                  style: text.bodySmall?.copyWith(color: AppColors.secondary),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.secondary),
        ],
      ),
    );
  }
}

/// Shows an image or a PDF straight from memory.
class DocumentContent extends StatefulWidget {
  const DocumentContent({super.key, required this.bytes, required this.isPdf});
  final Uint8List bytes;
  final bool isPdf;

  @override
  State<DocumentContent> createState() => _DocumentContentState();
}

class _DocumentContentState extends State<DocumentContent> {
  PdfControllerPinch? _pdf;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didUpdateWidget(DocumentContent old) {
    super.didUpdateWidget(old);
    if (old.bytes != widget.bytes) _open();
  }

  void _open() {
    final previous = _pdf;
    _pdf = widget.isPdf
        // A copy: the PDF engine may take ownership of the buffer it is given.
        ? PdfControllerPinch(
            document: PdfDocument.openData(Uint8List.fromList(widget.bytes)),
          )
        : null;
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  @override
  void dispose() {
    _pdf?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pdf = _pdf;
    if (pdf != null) {
      return PdfViewPinch(key: ObjectKey(pdf), controller: pdf);
    }
    return InteractiveViewer(
      maxScale: 5,
      child: Center(
        child: Image.memory(
          widget.bytes,
          semanticLabel: 'Document image',
          errorBuilder: (_, _, _) => const Text(HealthStrings.cannotPreview),
        ),
      ),
    );
  }
}

/// Title, description, category and medicine link: shared by upload and edit.
class DocumentFields extends ConsumerWidget {
  const DocumentFields({
    super.key,
    required this.title,
    required this.description,
    required this.category,
    required this.medicationId,
    required this.onCategory,
    required this.onMedication,
  });

  final TextEditingController title;
  final TextEditingController description;
  final DocumentCategory category;
  final String? medicationId;
  final ValueChanged<DocumentCategory> onCategory;
  final ValueChanged<String?> onMedication;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final medicines = ref.watch(medicationsProvider).value ?? const [];
    final linkedIsListed = medicines.any((m) => m.id == medicationId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: title,
          maxLength: 120,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Title'),
          validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a title' : null,
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: description,
          maxLength: 500,
          minLines: 2,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Description (optional)'),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<DocumentCategory>(
          initialValue: category,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Category'),
          items: [
            for (final c in DocumentCategory.values)
              DropdownMenuItem(value: c, child: Text(c.label)),
          ],
          onChanged: (c) => onCategory(c ?? category),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          initialValue: medicationId,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Linked medicine (optional)',
          ),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('None')),
            for (final m in medicines)
              DropdownMenuItem<String?>(
                value: m.id,
                child: Text('${m.name} · ${m.dosage}'),
              ),
            // Keeps a link to a paused (or still loading) medicine intact.
            if (medicationId != null && !linkedIsListed)
              DropdownMenuItem<String?>(
                value: medicationId,
                child: const Text('Current linked medicine'),
              ),
          ],
          onChanged: onMedication,
        ),
      ],
    );
  }
}
