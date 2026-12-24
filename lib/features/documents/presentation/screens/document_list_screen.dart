import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/document.dart';
import '../providers/document_providers.dart';
import '../widgets/document_widgets.dart';

class DocumentListScreen extends ConsumerStatefulWidget {
  const DocumentListScreen({super.key, this.initialCategory});
  final DocumentCategory? initialCategory;

  @override
  ConsumerState<DocumentListScreen> createState() => _DocumentListState();
}

class _DocumentListState extends ConsumerState<DocumentListScreen> {
  late DocumentFilter _filter = (
    category: widget.initialCategory,
    query: '',
    from: null,
    to: null,
  );
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _search(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      setState(
        () => _filter = (
          category: _filter.category,
          query: value,
          from: _filter.from,
          to: _filter.to,
        ),
      );
    });
  }

  void _setCategory(DocumentCategory? category) => setState(
    () => _filter = (
      category: category,
      query: _filter.query,
      from: _filter.from,
      to: _filter.to,
    ),
  );

  void _setDates(DateTime? from, DateTime? to) => setState(
    () => _filter = (
      category: _filter.category,
      query: _filter.query,
      from: from,
      to: to,
    ),
  );

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (picked != null && mounted) _setDates(picked.start, picked.end);
  }

  @override
  Widget build(BuildContext context) {
    final page = ref.watch(documentsProvider(_filter));
    final from = _filter.from;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          HealthStrings.allDocuments,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: HealthStrings.uploadDocument,
        onPressed: () => context.push(AppRoutes.uploadDocument),
        child: const Icon(Icons.upload_file_rounded),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: TextField(
                onChanged: _search,
                maxLength: 120,
                decoration: const InputDecoration(
                  hintText: 'Search by title',
                  counterText: '',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  for (final c in [null, ...DocumentCategory.values])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(c?.label ?? 'All'),
                        selected: _filter.category == c,
                        onSelected: (_) => _setCategory(c),
                      ),
                    ),
                ],
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Wrap(
                  children: [
                    TextButton.icon(
                      onPressed: _pickDates,
                      icon: const Icon(Icons.date_range_rounded),
                      label: Text(
                        from == null
                            ? 'Any date'
                            : '${formatFullDate(from)} – ${formatFullDate(_filter.to!)}',
                      ),
                    ),
                    if (from != null)
                      TextButton(
                        onPressed: () => _setDates(null, null),
                        child: const Text('Clear dates'),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: page.when(
                skipLoadingOnReload: true,
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => ErrorRetryView(
                  message: describeApiError(e),
                  onRetry: () => ref.invalidate(documentsProvider(_filter)),
                ),
                data: (p) => p.items.isEmpty
                    ? const EmptyStateView(
                        icon: Icons.folder_open_rounded,
                        title: HealthStrings.noMatchingDocuments,
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
                        children: [
                          for (final d in p.items)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: DocumentTile(document: d),
                            ),
                          if (p.total > p.items.length)
                            Text(
                              'Showing ${p.items.length} of ${p.total}. Use search or filters to see the rest.',
                              textAlign: TextAlign.center,
                            ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
