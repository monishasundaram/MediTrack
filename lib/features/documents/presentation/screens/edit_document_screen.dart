import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/document.dart';
import '../providers/document_providers.dart';
import '../widgets/document_widgets.dart';

class EditDocumentScreen extends ConsumerWidget {
  const EditDocumentScreen({super.key, required this.documentId});
  final String documentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final document = ref.watch(documentProvider(documentId));
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(HealthStrings.editDocument,
            style: Theme.of(context).textTheme.headlineSmall),
      ),
      body: SafeArea(
        child: document.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorRetryView(
            message: describeApiError(e),
            onRetry: () => ref.invalidate(documentProvider(documentId)),
          ),
          data: (d) => _EditForm(document: d),
        ),
      ),
    );
  }
}

class _EditForm extends ConsumerStatefulWidget {
  const _EditForm({required this.document});
  final HealthDocument document;

  @override
  ConsumerState<_EditForm> createState() => _EditFormState();
}

class _EditFormState extends ConsumerState<_EditForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.document.title);
  late final _description =
      TextEditingController(text: widget.document.description ?? '');
  late var _category = widget.document.category;
  late String? _medicationId = widget.document.medicationId;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final description = _description.text.trim();
    try {
      await ref.read(documentRepositoryProvider).update(
            widget.document.id,
            DocumentDetails(
              title: _title.text.trim(),
              description: description.isEmpty ? null : description,
              category: _category,
              medicationId: _medicationId,
            ),
          );
      if (!mounted) return;
      ref.invalidate(documentProvider(widget.document.id));
      ref.invalidate(documentSummaryProvider);
      ref.invalidate(documentsProvider);
      messenger.showSnackBar(
          const SnackBar(content: Text(HealthStrings.documentUpdated)));
      context.canPop()
          ? context.pop()
          : context.go(AppRoutes.documentPath(widget.document.id));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text(describeApiError(e))));
    }
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                label: HealthStrings.saveChanges,
                isLoading: _busy,
                onPressed: _save,
              ),
            ],
          ),
        ),
      );
}
