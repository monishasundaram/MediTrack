import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/auth_scaffold.dart' show AuthErrorBanner;
import '../../../dashboard/presentation/providers/dashboard_provider.dart';
import '../../domain/appointment.dart';
import '../providers/appointment_provider.dart';

class AddAppointmentScreen extends ConsumerStatefulWidget {
  const AddAppointmentScreen({super.key});

  @override
  ConsumerState<AddAppointmentScreen> createState() => _AddAppointmentScreenState();
}

class _AddAppointmentScreenState extends ConsumerState<AddAppointmentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _doctor = TextEditingController();
  final _location = TextEditingController();
  final _notes = TextEditingController();
  final _titleFocus = FocusNode();
  final _doctorFocus = FocusNode();
  final _locationFocus = FocusNode();
  final _notesFocus = FocusNode();

  DateTime? _date;
  TimeOfDay? _time;
  bool _whenMissing = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_title, _doctor, _location, _notes]) {
      c.dispose();
    }
    for (final f in [_titleFocus, _doctorFocus, _locationFocus, _notesFocus]) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 3650)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time ?? const TimeOfDay(hour: 10, minute: 0),
    );
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _save() async {
    if (_saving) return;
    final valid = _formKey.currentState?.validate() ?? false;
    setState(() => _whenMissing = _date == null || _time == null);
    if (!valid || _date == null || _time == null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(appointmentRepositoryProvider).create(
            NewAppointment(
              title: _title.text.trim(),
              doctorName: _doctor.text.trim(),
              location: _location.text.trim(),
              notes: _notes.text.trim(),
              startsAt: DateTime(_date!.year, _date!.month, _date!.day,
                  _time!.hour, _time!.minute),
            ),
          );
      refreshHealthData(ref);
      messenger.showSnackBar(const SnackBar(content: Text(HealthStrings.appointmentAdded)));
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = describeApiError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(HealthStrings.addAppointment, style: text.headlineSmall),
      ),
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SingleChildScrollView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: AppSpacing.screenPadding.add(const EdgeInsets.only(top: 8, bottom: 32)),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppTextField(
                        controller: _title,
                        focusNode: _titleFocus,
                        hint: 'Title (e.g. Cardiology check-up)',
                        icon: Icons.title_rounded,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.next,
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Please enter a title.'
                            : null,
                        readOnly: _saving,
                        onFieldSubmitted: (_) => _doctorFocus.requestFocus(),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppTextField(
                        controller: _doctor,
                        focusNode: _doctorFocus,
                        hint: 'Doctor (optional)',
                        icon: Icons.person_outline_rounded,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        readOnly: _saving,
                        onFieldSubmitted: (_) => _locationFocus.requestFocus(),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppTextField(
                        controller: _location,
                        focusNode: _locationFocus,
                        hint: 'Location (optional)',
                        icon: Icons.place_outlined,
                        textInputAction: TextInputAction.next,
                        readOnly: _saving,
                        onFieldSubmitted: (_) => _notesFocus.requestFocus(),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _saving ? null : _pickDate,
                              icon: const Icon(Icons.event_outlined),
                              label: Text(_date == null ? 'Pick date' : formatFullDate(_date!)),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _saving ? null : _pickTime,
                              icon: const Icon(Icons.schedule_rounded),
                              label: Text(_time == null
                                  ? 'Pick time'
                                  : formatClock(_time!.hour, _time!.minute)),
                            ),
                          ),
                        ],
                      ),
                      if (_whenMissing)
                        Padding(
                          padding: const EdgeInsets.only(top: 6, left: 4),
                          child: Text('Please choose a date and time.',
                              style: text.bodySmall?.copyWith(color: AppColors.error)),
                        ),
                      const SizedBox(height: AppSpacing.md),
                      AppTextField(
                        controller: _notes,
                        focusNode: _notesFocus,
                        hint: 'Notes (optional)',
                        icon: Icons.notes_rounded,
                        textInputAction: TextInputAction.done,
                        readOnly: _saving,
                        onFieldSubmitted: (_) => _save(),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      if (_error != null) ...[
                        AuthErrorBanner(message: _error!),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      AppButton(
                        label: 'Save appointment',
                        isLoading: _saving,
                        onPressed: _save,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
