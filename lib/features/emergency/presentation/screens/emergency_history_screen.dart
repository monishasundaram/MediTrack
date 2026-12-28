import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/network/api_error_message.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/emergency.dart';
import '../providers/emergency_providers.dart';

class EmergencyHistoryScreen extends ConsumerStatefulWidget {
  const EmergencyHistoryScreen({super.key});

  @override
  ConsumerState<EmergencyHistoryScreen> createState() =>
      _EmergencyHistoryScreenState();
}

class _EmergencyHistoryScreenState
    extends ConsumerState<EmergencyHistoryScreen> {
  final List<AlertRecord> _items = [];
  int _total = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repository = ref.read(emergencyRepositoryProvider);
    final recorder = ref.read(alertRecorderProvider);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_items.isEmpty) await recorder.flush();
      final page = await repository.alerts(offset: _items.length);
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _total = page.total;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeApiError(e);
        _loading = false;
      });
    }
  }

  Widget _body(BuildContext context) {
    if (_items.isEmpty) {
      if (_loading) return const Center(child: CircularProgressIndicator());
      if (_error != null) {
        return ErrorRetryView(message: _error!, onRetry: _load);
      }
      return const EmptyStateView(
        icon: Icons.history_rounded,
        title: 'No alerts yet',
        message: 'Emergency actions you take will be listed here.',
      );
    }
    final surface = Theme.of(context).colorScheme.surface;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        for (final a in _items)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              color: surface,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.type.label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(formatDateTime(a.createdAt)),
                  Text('Status: ${a.status.label}'),
                  Text('To: ${a.recipients.map((r) => r.name).join(', ')}'),
                  if (a.type != AlertType.call)
                    Text(
                      a.fix == null
                          ? 'Location not included'
                          : 'Location included',
                    ),
                  if (a.failureReason != null) Text(a.failureReason!),
                ],
              ),
            ),
          ),
        if (_error != null) Text(_error!, textAlign: TextAlign.center),
        if (_items.length < _total)
          TextButton(
            onPressed: _loading ? null : _load,
            child: Text(_loading ? 'Loading…' : 'Load more'),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      title: Text(
        'Alert history',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
    ),
    body: SafeArea(child: _body(context)),
  );
}
