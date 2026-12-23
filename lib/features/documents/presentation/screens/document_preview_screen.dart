import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/network/api_error_message.dart';
import '../../../../core/widgets/state_views.dart';
import '../providers/document_providers.dart';
import '../widgets/document_widgets.dart';

class DocumentPreviewScreen extends ConsumerWidget {
  const DocumentPreviewScreen({super.key, required this.documentId});
  final String documentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final document = ref.watch(documentProvider(documentId));
    final bytes = ref.watch(documentBytesProvider(documentId));
    final error = document.error ?? bytes.error;
    final d = document.value;
    final data = bytes.value;

    return Scaffold(
      appBar: AppBar(title: Text(d?.title ?? 'Preview')),
      body: SafeArea(
        child: error != null
            ? ErrorRetryView(
                message: describeApiError(error),
                onRetry: () {
                  ref.invalidate(documentProvider(documentId));
                  ref.invalidate(documentBytesProvider(documentId));
                },
              )
            : d == null || data == null
                ? const Center(child: CircularProgressIndicator())
                : DocumentContent(bytes: data, isPdf: d.isPdf),
      ),
    );
  }
}
