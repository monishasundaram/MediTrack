import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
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
import '../../../../core/widgets/state_views.dart';
import '../../../doses/presentation/widgets/dose_widgets.dart';
import '../../../reminders/reminder_coordinator.dart';
import '../../../reminders/reminder_scheduler.dart';
import '../../domain/appointment.dart';
import '../providers/appointment_provider.dart';

class AddAppointmentScreen extends StatelessWidget {
  const AddAppointmentScreen({super.key});

  @override
  Widget build(BuildContext context) => const AppointmentFormScreen();
}

class EditAppointmentScreen extends ConsumerWidget {
  const EditAppointmentScreen({super.key, required this.appointmentId});
  final String appointmentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appt = ref.watch(appointmentDetailsProvider(appointmentId));
    return appt.when(
      skipLoadingOnReload: true,
      data: (a) => AppointmentFormScreen(appointment: a),
      loading: () => Scaffold(
        appBar: AppBar(backgroundColor: Colors.transparent),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(backgroundColor: Colors.transparent),
        body: ErrorRetryView(
          message: describeApiError(e),
          onRetry: () =>
              ref.invalidate(appointmentDetailsProvider(appointmentId)),
        ),
      ),
    );
  }
}

/// One form for adding and editing. Field order: title, doctor, hospital,
/// speciality, reason, contact number, notes.
class AppointmentFormScreen extends ConsumerStatefulWidget {
  const AppointmentFormScreen({super.key, this.appointment});
  final Appointment? appointment;

  @override
  ConsumerState<AppointmentFormScreen> createState() => _FormState();
}

class _FormState extends ConsumerState<AppointmentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.appointment?.title);
  late final _doctor = TextEditingController(
    text: widget.appointment?.doctorName,
  );
  late final _hospital = TextEditingController(
    text: widget.appointment?.location,
  );
  late final _speciality = TextEditingController(
    text: widget.appointment?.speciality,
  );
  late final _reason = TextEditingController(text: widget.appointment?.reason);
  late final _contact = TextEditingController(
    text: widget.appointment?.contactNumber,
  );
  late final _notes = TextEditingController(text: widget.appointment?.notes);

  AppointmentType? _type;
  DateTime? _date;
  TimeOfDay? _time;
  late final Set<int> _reminders;
  String? _whenError;
  bool _typeMissing = false;

  bool get _isEdit => widget.appointment != null;

  @override
  void initState() {
    super.initState();
    final a = widget.appointment;
    _type = a?.type;
    if (a != null) {
      _date = DateTime(a.startsAt.year, a.startsAt.month, a.startsAt.day);
      _time = TimeOfDay(hour: a.startsAt.hour, minute: a.startsAt.minute);
    }
    _reminders = {
      ...a?.reminderMinutes ?? const [1440, 60],
    };
    Future.microtask(() {
      if (mounted) ref.read(appointmentActionsProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    for (final c in [
      _title, _doctor, _hospital, _speciality, _reason, _contact, _notes, //
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = _date ?? today;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      // An existing past visit keeps its own date selectable.
      firstDate: current.isBefore(today) ? current : today,
      lastDate: today.add(const Duration(days: 3650)),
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

  DateTime? get _startsAt => (_date == null || _time == null)
      ? null
      : DateTime(
          _date!.year,
          _date!.month,
          _date!.day,
          _time!.hour,
          _time!.minute,
        );

  bool get _timeUnchanged =>
      _isEdit &&
      _startsAt != null &&
      _startsAt!.isAtSameMomentAs(
        widget.appointment!.startsAt.copyWith(
          second: 0,
          millisecond: 0,
          microsecond: 0,
        ),
      );

  String? _checkWhen() {
    final at = _startsAt;
    if (at == null) return 'Please choose a date and time.';
    final mustBeFuture =
        !_isEdit ||
        (!_timeUnchanged &&
            widget.appointment!.status == AppointmentStatus.scheduled);
    return mustBeFuture && !at.isAfter(DateTime.now())
        ? 'Choose a date and time in the future.'
        : null;
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'This field is required.' : null;

  String? _phone(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return null;
    final ok =
        RegExp(r'^\+?[0-9 ()\-]{6,20}$').hasMatch(t) &&
        t.replaceAll(RegExp(r'\D'), '').length >= 6;
    return ok ? null : 'Enter a valid contact number.';
  }

  /// Asked only when the user wants a reminder and has notifications off.
  Future<void> _askPermission() async {
    try {
      final scheduler = ref.read(reminderSchedulerProvider);
      if (await scheduler.permission() == ReminderPermission.denied) {
        await scheduler.requestPermission();
        ref.invalidate(reminderPermissionProvider);
      }
    } catch (_) {
      // Saving must work even if the notification plugin does not.
    }
  }

  Future<void> _save() async {
    if (ref.read(appointmentActionsProvider).isSaving) return;
    final valid = _formKey.currentState?.validate() ?? false;
    setState(() {
      _whenError = _checkWhen();
      _typeMissing = _type == null;
    });
    if (!valid || _whenError != null || _type == null) return;
    FocusScope.of(context).unfocus();

    final data = NewAppointment(
      title: _title.text.trim(),
      doctorName: _doctor.text.trim(),
      location: _hospital.text.trim(),
      speciality: _speciality.text.trim(),
      reason: _reason.text.trim(),
      type: _type!,
      contactNumber: _contact.text.trim(),
      notes: _notes.text.trim(),
      startsAt: _startsAt!,
      reminderMinutes: _reminders.toList()..sort((a, b) => b - a),
      keepTime: _timeUnchanged,
    );
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    if (_reminders.isNotEmpty) await _askPermission();
    if (!mounted) return;
    final actions = ref.read(appointmentActionsProvider.notifier);
    final ok = _isEdit
        ? await actions.update(widget.appointment!.id, data)
        : await actions.create(data);
    if (!ok || !mounted) return; // the banner shows the reason
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          _isEdit
              ? HealthStrings.appointmentUpdated
              : HealthStrings.appointmentAdded,
        ),
      ),
    );
    router.pop();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final actions = ref.watch(appointmentActionsProvider);
    final saving = actions.isSaving;
    Widget field(
      TextEditingController c,
      String hint,
      IconData icon, {
      String? Function(String?)? validator,
      int max = 100,
      TextInputType? keyboard,
      TextCapitalization caps = TextCapitalization.words,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppTextField(
        controller: c,
        hint: hint,
        icon: icon,
        validator: validator,
        keyboardType: keyboard,
        textCapitalization: caps,
        textInputAction: TextInputAction.next,
        inputFormatters: [LengthLimitingTextInputFormatter(max)],
        readOnly: saving,
      ),
    );
    Widget error(String message) => Padding(
      padding: const EdgeInsets.only(top: 6, left: 4),
      child: Text(
        message,
        style: text.bodySmall?.copyWith(color: AppColors.error),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          _isEdit
              ? HealthStrings.editAppointment
              : HealthStrings.addAppointment,
          style: text.headlineSmall,
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: AppSpacing.screenPadding.add(
                const EdgeInsets.only(top: 8, bottom: 32),
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    field(
                      _title,
                      'Title (e.g. Cardiology check-up)',
                      Icons.title_rounded,
                      validator: _required,
                      max: 120,
                      caps: TextCapitalization.sentences,
                    ),
                    field(
                      _doctor,
                      'Doctor name',
                      Icons.person_outline_rounded,
                      validator: _required,
                    ),
                    field(
                      _hospital,
                      'Hospital or clinic',
                      Icons.local_hospital_outlined,
                      validator: _required,
                      max: 200,
                    ),
                    field(
                      _speciality,
                      'Medical speciality',
                      Icons.medical_services_outlined,
                      validator: _required,
                      max: 60,
                    ),
                    field(
                      _reason,
                      'Reason for visit',
                      Icons.help_outline_rounded,
                      validator: _required,
                      max: 300,
                      caps: TextCapitalization.sentences,
                    ),
                    Text('Type', style: text.titleMedium),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final t in AppointmentType.values)
                          ChoiceChip(
                            label: Text(t.label),
                            selected: _type == t,
                            onSelected: saving
                                ? null
                                : (_) => setState(() {
                                    _type = t;
                                    _typeMissing = false;
                                  }),
                          ),
                      ],
                    ),
                    if (_typeMissing) error('Please choose a type.'),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: saving ? null : _pickDate,
                            icon: const Icon(Icons.event_outlined),
                            label: Text(
                              _date == null
                                  ? 'Pick date'
                                  : formatFullDate(_date!),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: saving ? null : _pickTime,
                            icon: const Icon(Icons.schedule_rounded),
                            label: Text(
                              _time == null
                                  ? 'Pick time'
                                  : formatClock(_time!.hour, _time!.minute),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_whenError != null) error(_whenError!),
                    const SizedBox(height: AppSpacing.md),
                    field(
                      _contact,
                      'Contact number (optional)',
                      Icons.phone_outlined,
                      validator: _phone,
                      max: 20,
                      keyboard: TextInputType.phone,
                    ),
                    field(
                      _notes,
                      'Notes (optional)',
                      Icons.notes_rounded,
                      max: 500,
                      caps: TextCapitalization.sentences,
                    ),
                    Text('Remind me', style: text.titleMedium),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final choice in reminderChoices.entries)
                          FilterChip(
                            label: Text(choice.value),
                            selected: _reminders.contains(choice.key),
                            onSelected: saving
                                ? null
                                : (on) => setState(
                                    () => on
                                        ? _reminders.add(choice.key)
                                        : _reminders.remove(choice.key),
                                  ),
                          ),
                      ],
                    ),
                    if (_reminders.isNotEmpty) const ReminderPermissionBanner(),
                    const SizedBox(height: AppSpacing.lg),
                    if (actions.errorMessage != null) ...[
                      AuthErrorBanner(message: actions.errorMessage!),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    AppButton(
                      label: _isEdit
                          ? HealthStrings.saveChanges
                          : HealthStrings.saveAppointment,
                      isLoading: saving,
                      onPressed: _save,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
