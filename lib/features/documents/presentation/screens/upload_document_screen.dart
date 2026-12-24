import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_button.dart';
import '../../domain/document.dart';
import '../providers/document_providers.dart';
import '../widgets/document_widgets.dart';

class UploadDocumentScreen extends ConsumerStatefulWidget {
  const UploadDocumentScreen({super.key});

  @override
  ConsumerState<UploadDocumentScreen> createState() => _UploadState();
}

class _UploadState extends ConsumerState<UploadDocumentScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  var _category = DocumentCategory.prescription;
  String? _medicationId;
  PickedDocument? _file;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _choose(Future<PickedDocument?> Function() source) async {
    try {
      final file = await source();
      if (file == null || !mounted) return;
      // The server checks all of this again, including the real file type.
      if (!allowedExtensions.contains(file.extension)) {
        _say(HealthStrings.onlyPdfAndImages);
      } else if (file.bytes.isEmpty) {
        _say(HealthStrings.fileEmpty);
      } else if (file.bytes.length > maxDocumentBytes) {
        _say(HealthStrings.fileTooLarge);
      } else {
        setState(() => _file = file);
      }
    } catch (_) {
      if (mounted) _say(HealthStrings.cannotOpenFile);
    }
  }

  Future<void> _upload() async {
    final file = _file;
    if (file == null) return _say(HealthStrings.chooseFileFirst);
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final description = _description.text.trim();
    try {
      await ref
          .read(documentRepositoryProvider)
          .upload(
            file,
            DocumentDetails(
              title: _title.text.trim(),
              description: description.isEmpty ? null : description,
              category: _category,
              medicationId: _medicationId,
            ),
          );
      if (!mounted) return;
      ref.invalidate(documentSummaryProvider);
      ref.invalidate(documentsProvider);
      _say(HealthStrings.documentUploaded);
      context.canPop() ? context.pop() : context.go(AppRoutes.healthRecords);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _say(describeApiError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final files = ref.read(fileAccessProvider);
    final file = _file;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          HealthStrings.uploadDocument,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: [
                    TextButton.icon(
                      onPressed: _busy ? null : () => _choose(files.pickFile),
                      icon: const Icon(Icons.attach_file_rounded),
                      label: const Text(HealthStrings.chooseFile),
                    ),
                    TextButton.icon(
                      onPressed: _busy ? null : () => _choose(files.takePhoto),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text(HealthStrings.takePhoto),
                    ),
                  ],
                ),
                Text(
                  HealthStrings.fileRules,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: AppColors.secondary),
                ),
                if (file != null) ...[
                  const SizedBox(height: 12),
                  Text('${file.name} · ${formatFileSize(file.bytes.length)}'),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 300,
                    child: DocumentContent(
                      bytes: file.bytes,
                      isPdf: file.isPdf,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                DocumentFields(
                  title: _title,
                  description: _description,
                  category: _category,
                  medicationId: _medicationId,
                  onCategory: (c) => setState(() => _category = c),
                  onMedication: (m) => setState(() => _medicationId = m),
                ),
                const SizedBox(height: 20),
                AppButton(
                  label: HealthStrings.upload,
                  isLoading: _busy,
                  onPressed: _upload,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
