import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/appointment.dart';
import '../providers/appointment_provider.dart';
import '../widgets/appointment_filter_sheet.dart';
import '../widgets/appointment_tile.dart';

/// The appointment list ([history] false) and appointment history (true).
/// Search, filters and paging are all done by the server.
class AppointmentBrowserScreen extends ConsumerStatefulWidget {
  const AppointmentBrowserScreen({super.key, this.history = false});
  final bool history;

  @override
  ConsumerState<AppointmentBrowserScreen> createState() => _BrowserState();
}

class _BrowserState extends ConsumerState<AppointmentBrowserScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  late AppointmentFilter _filter;
  int _pages = 1;

  @override
  void initState() {
    super.initState();
    _filter = AppointmentFilter(
      view: widget.history ? AppointmentView.history : AppointmentView.all,
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _apply(AppointmentFilter filter) => setState(() {
    _filter = filter;
    _pages = 1;
  });

  AppointmentFilter _with({
    AppointmentView? view,
    AppointmentStatus? status,
    String? doctor,
  }) => AppointmentFilter(
    view: view ?? _filter.view,
    status: view == null ? _filter.status : status,
    doctor: doctor ?? _filter.doctor,
    type: _filter.type,
    speciality: _filter.speciality,
    from: _filter.from,
    to: _filter.to,
  );

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) _apply(_with(doctor: value.trim()));
    });
  }

  Future<void> _openFilters() async {
    final chosen = await showModalBottomSheet<AppointmentFilter>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          AppointmentFilterSheet(filter: _filter, showStatus: !widget.history),
    );
    if (chosen != null) _apply(chosen);
  }

  Widget _historyChip(
    String label,
    AppointmentView view,
    AppointmentStatus? status,
  ) => ChoiceChip(
    label: Text(label),
    selected: _filter.view == view && _filter.status == status,
    onSelected: (_) => _apply(_with(view: view, status: status)),
  );

  @override
  Widget build(BuildContext context) {
    final pages = [
      for (var i = 0; i < _pages; i++)
        ref.watch(appointmentPageProvider((_filter, i))),
    ];
    final items = [for (final p in pages) ...?p.value?.items];
    final total = pages.first.value?.total ?? 0;
    final last = pages.last;
    final chips = <String>[
      if (_filter.status != null && !widget.history) _filter.status!.label,
      ?_filter.type?.label,
      ?_filter.speciality,
      if (_filter.from != null)
        '${formatFullDate(_filter.from!)} – ${formatFullDate(_filter.to!)}',
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          widget.history
              ? HealthStrings.appointmentHistory
              : HealthStrings.allAppointments,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        actions: [
          IconButton(
            tooltip: HealthStrings.filters,
            onPressed: _openFilters,
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(appointmentPageProvider);
            await ref.read(appointmentPageProvider((_filter, 0)).future);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              TextField(
                controller: _search,
                onChanged: _onSearch,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  hintText: HealthStrings.searchDoctor,
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
              if (widget.history) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    _historyChip('Past', AppointmentView.history, null),
                    _historyChip('Upcoming', AppointmentView.upcoming, null),
                    _historyChip(
                      'Completed',
                      AppointmentView.all,
                      AppointmentStatus.completed,
                    ),
                    _historyChip(
                      'Cancelled',
                      AppointmentView.all,
                      AppointmentStatus.cancelled,
                    ),
                  ],
                ),
              ],
              if (chips.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final label in chips) Chip(label: Text(label)),
                    TextButton(
                      onPressed: () => _apply(
                        AppointmentFilter(
                          view: _filter.view,
                          status: widget.history ? _filter.status : null,
                          doctor: _filter.doctor,
                        ),
                      ),
                      child: const Text(HealthStrings.clearFilters),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              for (final a in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppointmentTile(appointment: a),
                ),
              if (last.hasError && !last.isLoading)
                SizedBox(
                  height: 280,
                  child: ErrorRetryView(
                    message: describeApiError(last.error!),
                    onRetry: () => ref.invalidate(
                      appointmentPageProvider((_filter, _pages - 1)),
                    ),
                  ),
                )
              else if (last.isLoading && last.value == null)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (items.isEmpty)
                EmptyStateView(
                  icon: Icons.event_busy_outlined,
                  title: _filter.isFiltering
                      ? HealthStrings.noMatches
                      : HealthStrings.noAppointmentsHere,
                )
              else if (items.length < total)
                TextButton(
                  onPressed: () => setState(() => _pages++),
                  child: const Text(HealthStrings.loadMore),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
