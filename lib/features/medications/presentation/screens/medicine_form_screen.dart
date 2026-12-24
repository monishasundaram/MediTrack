import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/utils/quantity.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/auth_scaffold.dart' show AuthErrorBanner;
import '../../../stock/domain/stock.dart';
import '../../domain/medication.dart';
import '../providers/medication_actions_provider.dart';

/// One form for BOTH adding a medicine and editing an existing one.
/// Pass [medication] to edit; leave it null to add.
class MedicineFormScreen extends ConsumerStatefulWidget {
  const MedicineFormScreen({super.key, this.medication});
  final Medication? medication;

  @override
  ConsumerState<MedicineFormScreen> createState() => _MedicineFormScreenState();
}

class _MedicineFormScreenState extends ConsumerState<MedicineFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _dosage;
  late final TextEditingController _stock;
  late final TextEditingController _threshold;
  late final TextEditingController _instructions;
  late final TextEditingController _perDose;
  String? _unit; // null until the user picks one: follows the form
  final _nameFocus = FocusNode();
  final _dosageFocus = FocusNode();
  final _stockFocus = FocusNode();
  final _thresholdFocus = FocusNode();
  final _instructionsFocus = FocusNode();

  late MedicationForm _form;
  late final List<String> _times;
  DateTime? _endDate;
  bool _timesMissing = false;

  bool get _isEdit => widget.medication != null;

  @override
  void initState() {
    super.initState();
    final m = widget.medication;
    _name = TextEditingController(text: m?.name ?? '');
    _dosage = TextEditingController(text: m?.dosage ?? '');
    _stock = TextEditingController(text: formatQty(m?.stockQuantity ?? 30));
    _threshold = TextEditingController(
      text: formatQty(m?.lowStockThreshold ?? 5),
    );
    _perDose = TextEditingController(text: formatQty(m?.unitsPerDose ?? 1));
    _unit = m?.stockUnit;
    _instructions = TextEditingController(text: m?.instructions ?? '');
    _form = m?.form ?? MedicationForm.tablet;
    _times = List.of(m?.times ?? const <String>[]);
    _endDate = m?.endDate;
    // Drop any stale error left by an earlier screen.
    Future.microtask(() {
      if (mounted) ref.read(medicationActionsProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _dosage,
      _stock,
      _threshold,
      _instructions,
      _perDose,
    ]) {
      c.dispose();
    }
    for (final f in [
      _nameFocus,
      _dosageFocus,
      _stockFocus,
      _thresholdFocus,
      _instructionsFocus,
    ]) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _addTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 8, minute: 0),
    );
    if (picked == null) return;
    final value = '${twoDigits(picked.hour)}:${twoDigits(picked.minute)}';
    if (_times.contains(value)) return;
    setState(() {
      _times
        ..add(value)
        ..sort();
      _timesMissing = false;
    });
  }

  Future<void> _pickEndDate() async {
    final now = DateTime.now();
    final initial = _endDate ?? now.add(const Duration(days: 30));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now.isBefore(initial) ? now : initial,
      lastDate: now.add(const Duration(days: 3650)),
    );
    if (picked != null) setState(() => _endDate = picked);
  }

  String? _requiredText(String? v) =>
      (v == null || v.trim().isEmpty) ? 'This field is required.' : null;

  String? _quantity(String? v) =>
      parseQty(v) == null ? 'Enter a number (0 or more).' : null;

  String get _shownUnit =>
      _unit ??
      switch (_form) {
        MedicationForm.tablet => 'tablets',
        MedicationForm.capsule => 'capsules',
        MedicationForm.syrup || MedicationForm.drops => 'ml',
        _ => 'units',
      };

  Future<void> _save() async {
    final actions = ref.read(medicationActionsProvider.notifier);
    if (ref.read(medicationActionsProvider).isSaving) return;
    final valid = _formKey.currentState?.validate() ?? false;
    setState(() => _timesMissing = _times.isEmpty);
    if (!valid || _times.isEmpty) return;
    FocusScope.of(context).unfocus();

    final data = NewMedication(
      name: _name.text.trim(),
      dosage: _dosage.text.trim(),
      form: _form,
      times: List.of(_times),
      stockQuantity: parseQty(_stock.text)!,
      lowStockThreshold: parseQty(_threshold.text)!,
      stockUnit: _shownUnit,
      unitsPerDose: parseQty(_perDose.text)!,
      keepStock:
          _isEdit &&
          _stock.text.trim() == formatQty(widget.medication!.stockQuantity),
      instructions: _instructions.text.trim(),
      endDate: _endDate,
    );
    final messenger = ScaffoldMessenger.of(context);
    final ok = _isEdit
        ? await actions.update(widget.medication!.id, data)
        : await actions.create(data);
    if (!ok || !mounted) return; // the error banner shows the reason
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          _isEdit ? HealthStrings.medicineUpdated : HealthStrings.medicineAdded,
        ),
      ),
    );
    // Normally returns to the previous screen; falls back to the list when
    // the form was opened directly (nothing to go back to).
    context.canPop() ? context.pop() : context.go(AppRoutes.medicines);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final actions = ref.watch(medicationActionsProvider);
    final saving = actions.isSaving;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          _isEdit ? HealthStrings.editMedicine : HealthStrings.addMedicine,
          style: text.headlineSmall,
        ),
      ),
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: AppSpacing.screenPadding.add(
                  const EdgeInsets.only(top: 8, bottom: 32),
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppTextField(
                        controller: _name,
                        focusNode: _nameFocus,
                        hint: 'Medicine name',
                        icon: Icons.medication_outlined,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        validator: _requiredText,
                        readOnly: saving,
                        onFieldSubmitted: (_) => _dosageFocus.requestFocus(),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppTextField(
                        controller: _dosage,
                        focusNode: _dosageFocus,
                        hint: 'Dosage (e.g. 500 mg)',
                        icon: Icons.colorize_outlined,
                        textInputAction: TextInputAction.next,
                        validator: _requiredText,
                        readOnly: saving,
                        onFieldSubmitted: (_) => _stockFocus.requestFocus(),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text('Form', style: text.titleMedium),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final f in MedicationForm.values)
                            ChoiceChip(
                              label: Text(f.label),
                              selected: _form == f,
                              onSelected: saving
                                  ? null
                                  : (_) => setState(() => _form = f),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text('Daily times', style: text.titleMedium),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final t in _times)
                            InputChip(
                              label: Text(formatHhmm(t)),
                              onDeleted: saving
                                  ? null
                                  : () => setState(() => _times.remove(t)),
                              deleteButtonTooltipMessage:
                                  'Remove ${formatHhmm(t)}',
                            ),
                          ActionChip(
                            avatar: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Add time'),
                            onPressed: saving ? null : _addTime,
                          ),
                        ],
                      ),
                      if (_timesMissing)
                        Padding(
                          padding: const EdgeInsets.only(top: 6, left: 4),
                          child: Text(
                            'Add at least one daily time.',
                            style: text.bodySmall?.copyWith(
                              color: AppColors.error,
                            ),
                          ),
                        ),
                      const SizedBox(height: AppSpacing.lg),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: AppTextField(
                              controller: _stock,
                              focusNode: _stockFocus,
                              hint: 'Units in stock',
                              icon: Icons.inventory_2_outlined,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9.]'),
                                ),
                              ],
                              textInputAction: TextInputAction.next,
                              validator: _quantity,
                              readOnly: saving,
                              onFieldSubmitted: (_) =>
                                  _thresholdFocus.requestFocus(),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: AppTextField(
                              controller: _threshold,
                              focusNode: _thresholdFocus,
                              hint: 'Alert at',
                              icon: Icons.notifications_active_outlined,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9.]'),
                                ),
                              ],
                              textInputAction: TextInputAction.next,
                              validator: _quantity,
                              readOnly: saving,
                              onFieldSubmitted: (_) =>
                                  _instructionsFocus.requestFocus(),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppTextField(
                        controller: _instructions,
                        focusNode: _instructionsFocus,
                        hint: 'Instructions (optional)',
                        icon: Icons.notes_rounded,
                        textInputAction: TextInputAction.done,
                        readOnly: saving,
                        onFieldSubmitted: (_) => _save(),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text('Stock counted in', style: text.titleMedium),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final u in stockUnits)
                            ChoiceChip(
                              label: Text(u),
                              selected: _shownUnit == u,
                              onSelected: saving
                                  ? null
                                  : (_) => setState(() => _unit = u),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Used per dose ($_shownUnit)',
                        style: text.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      AppTextField(
                        controller: _perDose,
                        hint: 'Units per dose',
                        icon: Icons.colorize_outlined,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        validator: (v) => (parseQty(v) ?? 0) > 0
                            ? null
                            : 'Enter a number above 0.',
                        readOnly: saving,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: saving ? null : _pickEndDate,
                              icon: const Icon(Icons.event_outlined),
                              label: Text(
                                _endDate == null
                                    ? 'Set end date (optional)'
                                    : 'Ends ${formatFullDate(_endDate!)}',
                              ),
                            ),
                          ),
                          if (_endDate != null)
                            IconButton(
                              tooltip: 'Clear end date',
                              onPressed: saving
                                  ? null
                                  : () => setState(() => _endDate = null),
                              icon: const Icon(Icons.close_rounded),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      if (actions.errorMessage != null) ...[
                        AuthErrorBanner(message: actions.errorMessage!),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      AppButton(
                        label: _isEdit
                            ? HealthStrings.saveChanges
                            : HealthStrings.saveMedicine,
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
      ),
    );
  }
}
