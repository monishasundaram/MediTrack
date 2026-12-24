import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/utils/quantity.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/auth_scaffold.dart' show AuthErrorBanner;
import '../../../../core/widgets/state_views.dart';
import '../../../reminders/reminder_coordinator.dart';
import '../../../reminders/reminder_scheduler.dart';
import '../../domain/stock.dart';
import '../providers/stock_providers.dart';

class UpdateStockScreen extends ConsumerWidget {
  const UpdateStockScreen({super.key, required this.medicineId});
  final String medicineId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(stockDetailProvider(medicineId));
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          HealthStrings.refill,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      body: SafeArea(
        child: detail.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorRetryView(
            message: describeApiError(e),
            onRetry: () => ref.invalidate(stockDetailProvider(medicineId)),
          ),
          data: (d) => _Form(item: d.item),
        ),
      ),
    );
  }
}

class _Form extends ConsumerStatefulWidget {
  const _Form({required this.item});
  final StockItem item;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  final _formKey = GlobalKey<FormState>();
  final _note = TextEditingController();
  late final TextEditingController _quantity;
  late final TextEditingController _perDose;
  late final TextEditingController _threshold;
  late final StockItem _original;
  late String _unit;
  late bool _reminderOn;
  String? _reminderTime;

  @override
  void initState() {
    super.initState();
    // Compared against on save, so only what the user edited is sent.
    _original = widget.item;
    _quantity = TextEditingController(text: formatQty(_original.quantity));
    _perDose = TextEditingController(text: formatQty(_original.unitsPerDose));
    _threshold = TextEditingController(text: formatQty(_original.threshold));
    _unit = _original.unit;
    _reminderOn = _original.reminderEnabled;
    _reminderTime = _original.reminderTime;
    Future.microtask(() {
      if (mounted) ref.read(stockActionsProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    for (final c in [_note, _quantity, _perDose, _threshold]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickTime() async {
    final parts = _reminderTime?.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: parts == null
          ? TimeOfDay.now()
          : TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
    );
    if (picked != null) {
      setState(
        () => _reminderTime =
            '${twoDigits(picked.hour)}:${twoDigits(picked.minute)}',
      );
    }
  }

  String? _number(String? v) =>
      parseQty(v) == null ? 'Enter a number (0 or more).' : null;

  String? _positive(String? v) =>
      (parseQty(v) ?? 0) > 0 ? null : 'Enter a number above 0.';

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    final quantity = parseQty(_quantity.text)!;
    final perDose = parseQty(_perDose.text)!;
    final threshold = parseQty(_threshold.text)!;
    final change = StockChange(
      quantity: quantity == _original.quantity ? null : quantity,
      note: _note.text.trim(),
      unitsPerDose: perDose == _original.unitsPerDose ? null : perDose,
      threshold: threshold == _original.threshold ? null : threshold,
      unit: _unit == _original.unit ? null : _unit,
      reminderEnabled: _reminderOn == _original.reminderEnabled
          ? null
          : _reminderOn,
      reminderTime: _reminderTime == _original.reminderTime
          ? null
          : _reminderTime,
      clearReminderTime:
          _reminderTime == null && _original.reminderTime != null,
    );
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (change.isEmpty) return router.pop();
    final ok = await ref
        .read(stockActionsProvider.notifier)
        .updateStock(_original.medicationId, change);
    if (!ok || !mounted) return;
    messenger.showSnackBar(
      const SnackBar(content: Text(HealthStrings.stockUpdated)),
    );
    router.pop();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final actions = ref.watch(stockActionsProvider);
    final saving = actions.isSaving;
    final permission = ref.watch(reminderPermissionProvider).value;
    const decimal = TextInputType.numberWithOptions(decimal: true);
    final digits = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))];

    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: AppSpacing.screenPadding.add(
          const EdgeInsets.only(top: 8, bottom: 32),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_original.name, style: text.titleMedium),
            const SizedBox(height: AppSpacing.md),
            Text('Current stock ($_unit)', style: text.bodySmall),
            const SizedBox(height: 4),
            AppTextField(
              controller: _quantity,
              hint: 'Current stock',
              icon: Icons.inventory_2_outlined,
              keyboardType: decimal,
              inputFormatters: digits,
              validator: _number,
              readOnly: saving,
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              controller: _note,
              hint: 'Reason for correction (optional)',
              icon: Icons.notes_rounded,
              inputFormatters: [LengthLimitingTextInputFormatter(300)],
              readOnly: saving,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Counted in', style: text.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final u in stockUnits)
                  ChoiceChip(
                    label: Text(u),
                    selected: _unit == u,
                    onSelected: saving
                        ? null
                        : (_) => setState(() => _unit = u),
                  ),
              ],
            ),
            if (_unit == 'bottles')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(HealthStrings.bottlesManual, style: text.bodySmall),
              ),
            const SizedBox(height: AppSpacing.md),
            Text('Used per dose', style: text.bodySmall),
            const SizedBox(height: 4),
            AppTextField(
              controller: _perDose,
              hint: 'Units per dose',
              icon: Icons.colorize_outlined,
              keyboardType: decimal,
              inputFormatters: digits,
              validator: _positive,
              readOnly: saving,
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Low-stock level', style: text.bodySmall),
            const SizedBox(height: 4),
            AppTextField(
              controller: _threshold,
              hint: 'Alert at',
              icon: Icons.warning_amber_rounded,
              keyboardType: decimal,
              inputFormatters: digits,
              validator: _number,
              readOnly: saving,
            ),
            const SizedBox(height: AppSpacing.md),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(HealthStrings.refillReminder),
              value: _reminderOn,
              onChanged: saving ? null : (v) => setState(() => _reminderOn = v),
            ),
            if (_reminderOn) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: saving ? null : _pickTime,
                      icon: const Icon(Icons.schedule_rounded),
                      label: Text(
                        _reminderTime == null
                            ? 'Choose alert time'
                            : 'Alert at ${formatHhmm(_reminderTime!)}',
                      ),
                    ),
                  ),
                  if (_reminderTime != null)
                    IconButton(
                      tooltip: 'Clear alert time',
                      onPressed: saving
                          ? null
                          : () => setState(() => _reminderTime = null),
                      icon: const Icon(Icons.close_rounded),
                    ),
                ],
              ),
              if (permission == ReminderPermission.denied)
                TextButton(
                  onPressed: () async {
                    await ref
                        .read(reminderSchedulerProvider)
                        .requestPermission();
                    ref.invalidate(reminderPermissionProvider);
                  },
                  child: const Text(
                    HealthStrings.allowNotifications,
                    style: TextStyle(color: AppColors.error),
                  ),
                ),
            ],
            const SizedBox(height: AppSpacing.lg),
            if (actions.errorMessage != null) ...[
              AuthErrorBanner(message: actions.errorMessage!),
              const SizedBox(height: AppSpacing.md),
            ],
            AppButton(
              label: HealthStrings.saveChanges,
              isLoading: saving,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}
