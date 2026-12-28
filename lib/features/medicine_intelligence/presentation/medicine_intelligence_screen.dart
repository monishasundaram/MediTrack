import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_error_message.dart';
import '../../../core/theme/app_colors.dart';
import '../data/medicine_intelligence_repository.dart';

class MedicineIntelligenceScreen extends ConsumerStatefulWidget {
  const MedicineIntelligenceScreen({super.key, this.documentId});
  final String? documentId;

  @override
  ConsumerState<MedicineIntelligenceScreen> createState() =>
      _MedicineIntelligenceScreenState();
}

class _MedicineIntelligenceScreenState
    extends ConsumerState<MedicineIntelligenceScreen> {
  final _query = TextEditingController();
  final _reviewedName = TextEditingController();
  Map<String, dynamic>? _search;
  Map<String, dynamic>? _safety;
  Map<String, dynamic>? _explanation;
  Map<String, dynamic>? _ocr;
  Map<String, dynamic>? _prescriptionSearch;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _query.dispose();
    _reviewedName.dispose();
    super.dispose();
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _run(Future<Map<String, dynamic>> Function() action,
      void Function(Map<String, dynamic>) save) async {
    final value = _query.text.trim();
    if (value.length < 2) {
      _message('Enter at least 2 characters.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final result = await action();
      if (mounted) setState(() => save(result));
    } catch (e) {
      if (mounted) setState(() => _error = describeApiError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _explain() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send public reference data to AI?'),
        content: const Text(
          'If you continue, the medicine name you entered and retrieved public '
          'reference excerpts will be sent to the configured external AI service. '
          'Your prescription, medication list, account details and health records '
          'are not sent. The explanation is informational, not medical advice.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('I agree, continue')),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    await _run(
      () => ref.read(medicineIntelligenceRepositoryProvider)
          .explain(_query.text.trim(), consent: true),
      (v) => _explanation = v,
    );
  }

  Future<void> _extract() async {
    final id = widget.documentId;
    if (id == null) return;
    setState(() { _busy = true; _error = null; });
    try {
      final result = await ref.read(medicineIntelligenceRepositoryProvider)
          .extractPrescription(id);
      if (mounted) {
        setState(() {
          _ocr = result;
          _reviewedName.text = '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = describeApiError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _searchReviewedName() async {
    final id = widget.documentId;
    final name = _reviewedName.text.trim();
    if (id == null || name.length < 2) {
      _message('Review and enter a medicine name first.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final result = await ref.read(medicineIntelligenceRepositoryProvider)
          .searchReviewedPrescription(id, name);
      if (mounted) {
        setState(() {
          _prescriptionSearch = result;
          _query.text = name;
          _search = result;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = describeApiError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('Medicine intelligence',
            style: theme.textTheme.headlineSmall),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const _Notice(),
            const SizedBox(height: 16),
            TextField(
              controller: _query,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _run(
                () => ref.read(medicineIntelligenceRepositoryProvider)
                    .search(_query.text.trim()),
                (v) => _search = v,
              ),
              decoration: const InputDecoration(
                labelText: 'Medicine name',
                hintText: 'Enter generic or brand name',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _busy ? null : () => _run(
                () => ref.read(medicineIntelligenceRepositoryProvider)
                    .search(_query.text.trim()),
                (v) => _search = v,
              ),
              icon: const Icon(Icons.search),
              label: const Text('Search references'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _run(
                () => ref.read(medicineIntelligenceRepositoryProvider)
                    .safety(_query.text.trim()),
                (v) => _safety = v,
              ),
              icon: const Icon(Icons.health_and_safety_outlined),
              label: const Text('View safety information'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _explain,
              icon: const Icon(Icons.auto_awesome_outlined),
              label: const Text('Explain with AI (optional)'),
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null) _ErrorCard(_error!),
            if (_search != null) _SearchResults(data: _search!),
            if (_safety != null) _SafetyResults(data: _safety!),
            if (_explanation != null) _ExplanationResults(data: _explanation!),
            if (widget.documentId != null) ...[
              const SizedBox(height: 24),
              Text('Prescription text review',
                  style: theme.textTheme.titleLarge),
              const Text('OCR runs locally on the server. Extracted text must '
                  'be reviewed manually; no medicine or dose is created.'),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : _extract,
                icon: const Icon(Icons.document_scanner_outlined),
                label: const Text('Extract prescription text'),
              ),
              if (_ocr != null) ...[
                Text('Status: ${_ocr!['status'] ?? 'unknown'}'),
                TextFormField(
                  initialValue: _ocr!['extracted_text']?.toString() ?? '',
                  minLines: 5,
                  maxLines: 12,
                  decoration: const InputDecoration(
                    labelText: 'Review extracted text',
                    alignLabelWithHint: true,
                  ),
                  onChanged: (v) {
                    // Keep editable OCR text transient and separate from the
                    // medicine name that the user explicitly verifies below.
                    _ocr = {..._ocr!, 'extracted_text': v};
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _reviewedName,
                  decoration: const InputDecoration(
                    labelText: 'Medicine name you have verified',
                    helperText: 'Enter the name yourself after reviewing OCR.',
                  ),
                ),
                FilledButton(
                  onPressed: _busy ? null : _searchReviewedName,
                  child: const Text('Search this reviewed name'),
                ),
              ],
              if (_prescriptionSearch != null)
                _SearchResults(data: _prescriptionSearch!),
            ],
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice();
  @override
  Widget build(BuildContext context) => Card(
    color: AppColors.accent,
    child: const Padding(
      padding: EdgeInsets.all(14),
      child: Text(
        'Informational references only. Sources are primarily U.S.-based and '
        'do not establish approval or availability in India. Do not start, stop '
        'or change a medicine based on these results.',
      ),
    ),
  );
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Text(message, style: const TextStyle(color: AppColors.error)),
    ),
  );
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final sources = data['sources'] is List ? data['sources'] as List : [];
    final concepts = data['concepts'] is List ? data['concepts'] as List : [];
    final labels = data['dailymed_labels'] is List
        ? data['dailymed_labels'] as List : [];
    final fda = data['fda_labels'] is List ? data['fda_labels'] as List : [];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 18),
      Text('Reference results', style: Theme.of(context).textTheme.titleLarge),
      for (final item in concepts) _RecordCard(
        title: item['name']?.toString() ?? 'Medicine concept',
        subtitle: '${item['term_type'] ?? ''} • ${item['source_name'] ?? ''}',
        url: item['source_url']?.toString(),
      ),
      for (final item in labels) _RecordCard(
        title: item['title']?.toString() ?? 'DailyMed label',
        subtitle: '${item['source_name'] ?? ''} • ${item['jurisdiction'] ?? ''}',
        url: item['label_url']?.toString(),
      ),
      for (final item in fda) _RecordCard(
        title: ((item['brand_names'] as List?) ?? const []).join(', ').isEmpty
            ? ((item['generic_names'] as List?) ?? const []).join(', ')
            : ((item['brand_names'] as List?) ?? const []).join(', '),
        subtitle: '${item['source_name'] ?? 'FDA'} • ${item['jurisdiction'] ?? ''}',
        url: item['source_url']?.toString(),
      ),
      const Text('Source availability'),
      for (final source in sources)
        ListTile(
          dense: true,
          title: Text(source['source_name']?.toString() ?? 'Source'),
          subtitle: Text('${source['status']} • ${source['message'] ?? source['jurisdiction'] ?? ''}'),
        ),
      if (concepts.isEmpty && labels.isEmpty && fda.isEmpty)
        const Text('No reference records were returned by the available sources.'),
      if (data['disclaimer'] != null) Text(data['disclaimer'].toString()),
    ]);
  }
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({required this.title, required this.subtitle, this.url});
  final String title, subtitle;
  final String? url;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.open_in_new),
      onTap: url == null ? null : () => _showSource(context, url!),
    ),
  );
}

void _showSource(BuildContext context, String url) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Reference URL'),
      content: SelectableText(url),
      actions: [TextButton(
        onPressed: () => Navigator.pop(ctx),
        child: const Text('Close'),
      )],
    ),
  );
}

class _SafetyResults extends StatelessWidget {
  const _SafetyResults({required this.data});
  final Map<String, dynamic> data;
  @override
  Widget build(BuildContext context) {
    final sections = [
      ('Side effects', data['side_effects']),
      ('Serious warnings', data['serious_warnings']),
      ('Precautions', data['precautions']),
      ('Contraindications', data['contraindications']),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 18),
      Text('Safety information', style: Theme.of(context).textTheme.titleLarge),
      for (final source in (data['sources'] as List? ?? const []))
        Card(
          child: ListTile(
            dense: true,
            title: Text(source['source_name']?.toString() ?? 'Source'),
            subtitle: Text(
              '${source['status'] ?? 'unknown'} • '
              '${source['jurisdiction'] ?? 'Jurisdiction not supplied'}'
              '${source['message'] == null ? '' : '\n${source['message']}'}'
              '${source['retrieved_at'] == null ? '' : '\nRetrieved: ${source['retrieved_at']}'}',
            ),
          ),
        ),
      for (final section in sections) ...[
        Text(section.$1, style: Theme.of(context).textTheme.titleMedium),
        if (section.$2 is List && (section.$2 as List).isNotEmpty)
          for (final entry in section.$2 as List)
            Card(child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry['title']?.toString() ?? section.$1),
                  for (final paragraph in (entry['content'] as List? ?? const []))
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(paragraph.toString()),
                    ),
                  Text('${entry['source_name']} • ${entry['jurisdiction']}'),
                  SelectableText(entry['source_url']?.toString() ?? ''),
                ],
              ),
            ))
        else
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text('No section was returned. This does not mean there are no risks.'),
          ),
      ],
      for (final item in (data['limitations'] as List? ?? const []))
        Text('• ${item.toString()}'),
      if (data['disclaimer'] != null) Text(data['disclaimer'].toString()),
    ]);
  }
}

class _ExplanationResults extends StatelessWidget {
  const _ExplanationResults({required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('AI explanation', style: Theme.of(context).textTheme.titleLarge),
        Text(data['summary']?.toString() ?? ''),
        for (final point in (data['points'] as List? ?? const []))
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '• ${point['text']} '
              '[Sources: ${(point['source_ids'] as List? ?? const []).join(', ')}]',
            ),
          ),
        if ((data['citations'] as List? ?? const []).isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Source citations',
              style: Theme.of(context).textTheme.titleMedium),
          for (final citation in data['citations'] as List)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(citation['source_name']?.toString() ?? 'Source'),
                    Text(citation['jurisdiction']?.toString() ??
                        'Jurisdiction not supplied'),
                    if (citation['retrieved_at'] != null)
                      Text('Retrieved: ${citation['retrieved_at']}'),
                    if (citation['url'] != null)
                      SelectableText(citation['url'].toString()),
                  ],
                ),
              ),
            ),
        ],
        const SizedBox(height: 8),
        const Text(
          'AI output can be incomplete or incorrect. Verify the cited source '
          'material. This is not medical advice.',
        ),
      ]),
    ),
  );
}
