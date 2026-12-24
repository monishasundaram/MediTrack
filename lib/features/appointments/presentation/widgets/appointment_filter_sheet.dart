import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/utils/date_format.dart';
import '../../domain/appointment.dart';
import '../providers/appointment_provider.dart';

/// Returns the chosen filter, or nothing if dismissed.
class AppointmentFilterSheet extends ConsumerStatefulWidget {
  const AppointmentFilterSheet({
    super.key,
    required this.filter,
    required this.showStatus,
  });
  final AppointmentFilter filter;
  final bool showStatus;

  @override
  ConsumerState<AppointmentFilterSheet> createState() => _SheetState();
}

class _SheetState extends ConsumerState<AppointmentFilterSheet> {
  late AppointmentStatus? _status = widget.filter.status;
  late AppointmentType? _type = widget.filter.type;
  late String? _speciality = widget.filter.speciality;
  late DateTime? _from = widget.filter.from;
  late DateTime? _to = widget.filter.to;

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 10),
      lastDate: DateTime(now.year + 10, 12, 31),
      initialDateRange: _from == null
          ? null
          : DateTimeRange(start: _from!, end: _to!),
    );
    if (picked != null) {
      setState(() {
        _from = picked.start;
        _to = picked.end;
      });
    }
  }

  Widget _chips<T>(
    String title,
    List<(T, String)> options,
    T? selected,
    void Function(T?) onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (value, label) in options)
              ChoiceChip(
                label: Text(label),
                selected: selected == value,
                onSelected: (on) =>
                    setState(() => onChanged(on ? value : null)),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final specialities = ref.watch(specialitiesProvider).value ?? const [];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              HealthStrings.filters,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            if (widget.showStatus)
              _chips<AppointmentStatus>(
                'Status',
                [for (final s in AppointmentStatus.values) (s, s.label)],
                _status,
                (v) => _status = v,
              ),
            _chips<AppointmentType>(
              'Type',
              [for (final t in AppointmentType.values) (t, t.label)],
              _type,
              (v) => _type = v,
            ),
            if (specialities.isNotEmpty)
              _chips<String>(
                'Speciality',
                [for (final s in specialities) (s, s)],
                _speciality,
                (v) => _speciality = v,
              ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _pickRange,
              icon: const Icon(Icons.date_range_rounded),
              label: Text(
                _from == null
                    ? 'Any date'
                    : '${formatFullDate(_from!)} – ${formatFullDate(_to!)}',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                AppointmentFilter(
                  view: widget.filter.view,
                  doctor: widget.filter.doctor,
                  status: widget.showStatus ? _status : widget.filter.status,
                  type: _type,
                  speciality: _speciality,
                  from: _from,
                  to: _to,
                ),
              ),
              child: const Text(HealthStrings.applyFilters),
            ),
          ],
        ),
      ),
    );
  }
}
