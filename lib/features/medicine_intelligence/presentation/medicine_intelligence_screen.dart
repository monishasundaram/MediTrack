import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_error_message.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/source_launcher.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/state_views.dart';
import '../data/medicine_intelligence_repository.dart';

enum _Op { search, safety, explain, ocr }

class MedicineIntelligenceScreen extends ConsumerStatefulWidget {
  const MedicineIntelligenceScreen({super.key, this.documentId});
  final String? documentId;

  @override
  ConsumerState<MedicineIntelligenceScreen> createState() =>
      _MedicineIntelligenceScreenState();
}

class _MedicineIntelligenceScreenState
    extends ConsumerState<MedicineIntelligenceScreen>
    with SingleTickerProviderStateMixin {
  final _query = TextEditingController();
  final _reviewedName = TextEditingController();
  final _ocrText = TextEditingController();
  late final TabController _tabs = TabController(length: 3, vsync: this)
    ..addListener(() => setState(() {}));

  Map<String, dynamic>? _search;
  Map<String, dynamic>? _safety;
  Map<String, dynamic>? _explanation;
  Map<String, dynamic>? _ocr;

  /// The medicine name each result belongs to, so an edited search box can
  /// never make old results look like they are about another medicine.
  final Map<_Op, String> _resultFor = {};
  final Map<_Op, String> _errors = {};
  final Map<_Op, VoidCallback> _retries = {};
  _Op? _running;

  bool get _busy => _running != null;

  @override
  void dispose() {
    _tabs.dispose();
    _query.dispose();
    _reviewedName.dispose();
    _ocrText.dispose();
    super.dispose();
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  /// Runs one request at a time and records its result or error.
  Future<void> _perform(
    _Op op,
    Future<Map<String, dynamic>> Function() action,
    void Function(Map<String, dynamic>) save,
    VoidCallback retry,
  ) async {
    if (_busy) return;
    setState(() {
      _running = op;
      _errors.remove(op);
      _retries[op] = retry;
    });
    try {
      final result = await action();
      if (mounted) setState(() => save(result));
    } catch (e) {
      if (mounted) setState(() => _errors[op] = describeApiError(e));
    } finally {
      if (mounted) setState(() => _running = null);
    }
  }

  String? _validQuery() {
    final value = _query.text.trim();
    if (value.length < 2) {
      _message('Enter at least 2 characters.');
      return null;
    }
    FocusScope.of(context).unfocus();
    return value;
  }

  Future<void> _runSearch() async {
    final name = _validQuery();
    if (name == null) return;
    await _perform(
      _Op.search,
      () => ref.read(medicineIntelligenceRepositoryProvider).search(name),
      (v) {
        _search = v;
        _resultFor[_Op.search] = name;
      },
      _runSearch,
    );
  }

  Future<void> _runSafety() async {
    final name = _validQuery();
    if (name == null) return;
    await _perform(
      _Op.safety,
      () => ref.read(medicineIntelligenceRepositoryProvider).safety(name),
      (v) {
        _safety = v;
        _resultFor[_Op.safety] = name;
      },
      _runSafety,
    );
  }

  Future<void> _explain() async {
    if (_busy) return;
    final name = _validQuery();
    if (name == null) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send public reference data to AI?'),
        content: const SingleChildScrollView(
          child: Text(
            'If you continue, the medicine name you entered and retrieved '
            'public reference excerpts will be sent to the configured external '
            'AI service. Your prescription, medication list, account details '
            'and health records are not sent. The explanation is '
            'informational, not medical advice.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('I agree, continue'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    await _perform(
      _Op.explain,
      () => ref
          .read(medicineIntelligenceRepositoryProvider)
          .explain(name, consent: true),
      (v) {
        _explanation = v;
        _resultFor[_Op.explain] = name;
      },
      _explain,
    );
  }

  Future<void> _extract() async {
    final id = widget.documentId;
    if (id == null) return;
    await _perform(
      _Op.ocr,
      () => ref
          .read(medicineIntelligenceRepositoryProvider)
          .extractPrescription(id),
      (v) {
        _ocr = v;
        _ocrText.text = v['extracted_text']?.toString() ?? '';
        _reviewedName.clear();
      },
      _extract,
    );
  }

  Future<void> _searchReviewedName() async {
    final id = widget.documentId;
    final name = _reviewedName.text.trim();
    if (id == null || name.length < 2) {
      _message('Review and enter a medicine name first.');
      return;
    }
    FocusScope.of(context).unfocus();
    await _perform(
      _Op.search,
      () => ref
          .read(medicineIntelligenceRepositoryProvider)
          .searchReviewedPrescription(id, name),
      (v) {
        _query.text = name;
        _search = v;
        _resultFor[_Op.search] = name;
      },
      _searchReviewedName,
    );
  }

  void _submit() {
    switch (_tabs.index) {
      case 0:
        _runSearch();
      case 1:
        _runSafety();
      default:
        _explain();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          'Medicine intelligence',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            TextField(
              controller: _query,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Medicine name',
                hintText: 'Enter generic or brand name',
                prefixIcon: Icon(Icons.medication_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TabBar(
              controller: _tabs,
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.secondary,
              indicatorColor: AppColors.primary,
              dividerColor: AppColors.accent,
              tabs: const [
                Tab(text: 'References'),
                Tab(text: 'Safety'),
                Tab(text: 'AI explain'),
              ],
            ),
            const SizedBox(height: 16),
            ...switch (_tabs.index) {
              0 => _referencesTab(),
              1 => _safetyTab(),
              _ => _explainTab(),
            },
          ],
        ),
      ),
    );
  }

  /// Button, progress, error and "results for" line shared by the three tabs.
  List<Widget> _actionArea(
    _Op op, {
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) => [
    FilledButton.icon(
      onPressed: _busy ? null : onPressed,
      icon: Icon(icon),
      label: Text(label),
    ),
    const SizedBox(height: 12),
    if (_running == op) const LinearProgressIndicator(),
    if (_errors[op] != null)
      _ErrorCard(message: _errors[op]!, onRetry: _busy ? null : _retries[op]),
    if (_resultFor[op] != null)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          'Showing results for “${_resultFor[op]}”',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
  ];

  List<Widget> _referencesTab() => [
    const _Notice(
      'Informational references only. Sources are primarily U.S.-based and do '
      'not establish approval or availability in India. Do not start, stop or '
      'change a medicine based on these results.',
    ),
    if (widget.documentId != null) ...[_ocrCard(), const SizedBox(height: 12)],
    ..._actionArea(
      _Op.search,
      icon: Icons.search,
      label: 'Search references',
      onPressed: _runSearch,
    ),
    if (_search != null && _strings(_search!['suggestions']).isNotEmpty) ...[
      const Text('Did you mean:'),
      Wrap(
        spacing: 8,
        children: [
          for (final name in _strings(_search!['suggestions']))
            ActionChip(
              label: Text(name),
              onPressed: _busy
                  ? null
                  : () {
                      _query.text = name;
                      _runSearch();
                    },
            ),
        ],
      ),
    ],
    if (_search != null)
      _SearchResults(data: _search!)
    else if (_running != _Op.search && _errors[_Op.search] == null)
      const EmptyStateView(
        compact: true,
        icon: Icons.menu_book_outlined,
        title: 'Look up a medicine',
        message: 'Search by generic or brand name to see public references.',
      ),
  ];

  List<Widget> _safetyTab() => [
    const _Notice(
      'Safety labels can be incomplete. Missing information does not mean a '
      'medicine is safe. Ask a doctor or pharmacist before acting on it.',
    ),
    ..._actionArea(
      _Op.safety,
      icon: Icons.health_and_safety_outlined,
      label: 'View safety information',
      onPressed: _runSafety,
    ),
    if (_safety != null)
      _SafetyResults(data: _safety!)
    else if (_running != _Op.safety && _errors[_Op.safety] == null)
      const EmptyStateView(
        compact: true,
        icon: Icons.health_and_safety_outlined,
        title: 'No safety information loaded',
        message: 'Enter a medicine name, then tap the button above.',
      ),
  ];

  List<Widget> _explainTab() => [
    const _Notice(
      'AI output can be incomplete or incorrect. Verify it against the cited '
      'sources. This is not medical advice.',
    ),
    ..._actionArea(
      _Op.explain,
      icon: Icons.auto_awesome_outlined,
      label: 'Explain with AI',
      onPressed: _explain,
    ),
    if (_explanation != null)
      _ExplanationResults(data: _explanation!)
    else if (_running != _Op.explain && _errors[_Op.explain] == null)
      const EmptyStateView(
        compact: true,
        icon: Icons.auto_awesome_outlined,
        title: 'Optional AI explanation',
        message: 'You will be asked for consent before anything is sent.',
      ),
  ];

  Widget _ocrCard() => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Prescription text review',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        const Text(
          'OCR runs locally on the server. Extracted text must be reviewed '
          'manually; no medicine or dose is created.',
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _busy ? null : _extract,
          icon: const Icon(Icons.document_scanner_outlined),
          label: const Text('Extract prescription text'),
        ),
        if (_running == _Op.ocr) const LinearProgressIndicator(),
        if (_errors[_Op.ocr] != null)
          _ErrorCard(
            message: _errors[_Op.ocr]!,
            onRetry: _busy ? null : _retries[_Op.ocr],
          ),
        if (_ocr != null) ...[
          const SizedBox(height: 8),
          Text('Status: ${_ocr!['status'] ?? 'unknown'}'),
          const SizedBox(height: 8),
          TextField(
            controller: _ocrText,
            minLines: 4,
            maxLines: 10,
            decoration: const InputDecoration(
              labelText: 'Review extracted text',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reviewedName,
            decoration: const InputDecoration(
              labelText: 'Medicine name you have verified',
              helperText: 'Enter the name yourself after reviewing OCR.',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _searchReviewedName,
            child: const Text('Search this reviewed name'),
          ),
        ],
      ],
    ),
  );
}

List<Map<dynamic, dynamic>> _maps(Object? value) =>
    value is List ? value.whereType<Map>().toList() : const [];

List<String> _strings(Object? value) =>
    value is List ? value.map((v) => v.toString()).toList() : const [];

class _Notice extends StatelessWidget {
  const _Notice(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: AppCard(
      color: AppColors.accent,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    ),
  );
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message, style: const TextStyle(color: AppColors.error)),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Try again'),
          ),
        ],
      ),
    ),
  );
}

/// One white card with the spacing used by every result.
class _Block extends StatelessWidget {
  const _Block({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

class _SourceStatus extends StatelessWidget {
  const _SourceStatus(this.source);
  final Map<dynamic, dynamic> source;

  @override
  Widget build(BuildContext context) {
    final status = source['status']?.toString() ?? 'unknown';
    final ok = const {
      'ok',
      'available',
      'success',
    }.contains(status.toLowerCase());
    final details = [
      status,
      source['jurisdiction']?.toString() ?? 'Jurisdiction not supplied',
      if (source['message'] != null) source['message'].toString(),
      if (source['retrieved_at'] != null)
        'Retrieved: ${source['retrieved_at']}',
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            ok ? Icons.check_circle_outline : Icons.info_outline,
            size: 20,
            color: AppColors.secondary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  source['source_name']?.toString() ?? 'Source',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(details.join(' • ')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Record {
  const _Record(this.kind, this.title, this.detail, this.url);
  final String kind, title, detail;
  final String? url;
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final sources = _maps(data['sources']);
    final groups = <String, List<_Record>>{};
    final jurisdictions = <String, String>{
      for (final s in sources)
        if (s['jurisdiction'] != null)
          s['source_name']?.toString() ?? 'Source': s['jurisdiction']
              .toString(),
    };

    void add(Map item, String fallbackSource, _Record record) {
      final name = item['source_name']?.toString() ?? fallbackSource;
      if (item['jurisdiction'] != null) {
        jurisdictions[name] = item['jurisdiction'].toString();
      }
      (groups[name] ??= []).add(record);
    }

    for (final item in _maps(data['concepts'])) {
      add(
        item,
        'Source',
        _Record(
          'Medicine concept',
          item['name']?.toString() ?? 'Medicine concept',
          item['term_type']?.toString() ?? '',
          item['source_url']?.toString(),
        ),
      );
    }
    for (final item in _maps(data['dailymed_labels'])) {
      add(
        item,
        'DailyMed',
        _Record(
          'Reference label',
          item['title']?.toString() ?? 'DailyMed label',
          '',
          item['label_url']?.toString(),
        ),
      );
    }
    for (final item in _maps(data['fda_labels'])) {
      final brands = _strings(item['brand_names']).join(', ');
      final generics = _strings(item['generic_names']).join(', ');
      add(
        item,
        'FDA',
        _Record(
          'Reference label',
          brands.isNotEmpty
              ? brands
              : (generics.isNotEmpty ? generics : 'FDA label'),
          brands.isNotEmpty ? generics : '',
          item['source_url']?.toString(),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (groups.isEmpty)
          const EmptyStateView(
            compact: true,
            icon: Icons.search_off,
            title: 'No records found',
            message:
                'No reference records were returned by the available sources.',
          ),
        for (final group in groups.entries) ...[
          SectionHeader(group.key),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              jurisdictions[group.key] ?? 'Jurisdiction not supplied',
              style: const TextStyle(color: AppColors.secondary),
            ),
          ),
          for (final record in group.value)
            _Block(
              children: [
                Text(
                  record.kind,
                  style: const TextStyle(color: AppColors.secondary),
                ),
                Text(
                  record.title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (record.detail.isNotEmpty) Text(record.detail),
                if (record.url != null) _SourceLink(record.url!),
              ],
            ),
        ],
        if (sources.isNotEmpty) ...[
          const SectionHeader('Source availability'),
          _Block(children: [for (final s in sources) _SourceStatus(s)]),
        ],
        if (data['disclaimer'] != null) Text(data['disclaimer'].toString()),
      ],
    );
  }
}

/// Opens https links in the browser; any address can still be copied.
class _SourceLink extends ConsumerWidget {
  const _SourceLink(this.url);
  final String url;

  Future<void> _open(BuildContext context, WidgetRef ref, Uri uri) async {
    final launch = ref.read(sourceLauncherProvider);
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launch(uri);
    } catch (_) {
      opened = false;
    }
    if (!opened) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not open the link. Copy it instead.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      icon: const Icon(Icons.open_in_new, size: 18),
      label: const Text('View source link'),
      onPressed: () {
        final uri = secureSourceUri(url);
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Reference URL'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(url),
                  if (uri == null) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Only secure https links can be opened. You can still '
                      'copy this one.',
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: url));
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('Copy link'),
              ),
              if (uri != null)
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _open(context, ref, uri);
                  },
                  child: const Text('Open in browser'),
                ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _SafetyResults extends StatelessWidget {
  const _SafetyResults({required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final sources = _maps(data['sources']);
    final sections = [
      ('Serious warnings', data['serious_warnings'], Icons.warning_amber),
      ('Contraindications', data['contraindications'], Icons.block),
      ('Side effects', data['side_effects'], Icons.sick_outlined),
      ('Precautions', data['precautions'], Icons.shield_outlined),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (title, value, icon) in sections) ...[
          SectionHeader(title),
          if (_maps(value).isEmpty)
            const _Block(
              children: [
                Text(
                  'No section was returned. This does not mean there are no '
                  'risks.',
                ),
              ],
            )
          else
            for (final entry in _maps(value))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  padding: EdgeInsets.zero,
                  child: ExpansionTile(
                    shape: const Border(),
                    collapsedShape: const Border(),
                    initiallyExpanded:
                        title == 'Serious warnings' ||
                        title == 'Contraindications',
                    leading: Icon(icon, color: AppColors.secondary),
                    title: Text(entry['title']?.toString() ?? title),
                    subtitle: Text(
                      '${entry['source_name'] ?? 'Source'} • '
                      '${entry['jurisdiction'] ?? 'Jurisdiction not supplied'}',
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final paragraph in _strings(entry['content']))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(paragraph),
                        ),
                      if (entry['source_url'] != null)
                        _SourceLink(entry['source_url'].toString()),
                    ],
                  ),
                ),
              ),
        ],
        if (sources.isNotEmpty) ...[
          const SectionHeader('Source information'),
          _Block(children: [for (final s in sources) _SourceStatus(s)]),
        ],
        for (final item in _strings(data['limitations'])) Text('• $item'),
        if (data['disclaimer'] != null) Text(data['disclaimer'].toString()),
      ],
    );
  }
}

class _ExplanationResults extends StatelessWidget {
  const _ExplanationResults({required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final summary = data['summary']?.toString() ?? '';
    final points = _maps(data['points']);
    final citations = _maps(data['citations']);
    if (summary.isEmpty && points.isEmpty) {
      return const EmptyStateView(
        compact: true,
        icon: Icons.search_off,
        title: 'No explanation returned',
        message: 'Check the Safety and References tabs instead.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (summary.isNotEmpty) ...[
          const SectionHeader('AI summary'),
          _Block(children: [Text(summary)]),
        ],
        if (points.isNotEmpty) ...[
          const SectionHeader('Important points'),
          for (final point in points)
            _Block(
              children: [
                Text(point['text']?.toString() ?? ''),
                const SizedBox(height: 6),
                Text(
                  'Sources: ${_strings(point['source_ids']).join(', ')}',
                  style: const TextStyle(color: AppColors.secondary),
                ),
              ],
            ),
        ],
        if (citations.isNotEmpty) ...[
          const SectionHeader('Source citations'),
          for (final citation in citations)
            _Block(
              children: [
                Text(
                  citation['source_name']?.toString() ?? 'Source',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  citation['jurisdiction']?.toString() ??
                      'Jurisdiction not supplied',
                ),
                if (citation['retrieved_at'] != null)
                  Text('Retrieved: ${citation['retrieved_at']}'),
                if (citation['url'] != null)
                  _SourceLink(citation['url'].toString()),
              ],
            ),
        ],
      ],
    );
  }
}
