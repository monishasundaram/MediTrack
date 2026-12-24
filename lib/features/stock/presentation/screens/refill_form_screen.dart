import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/utils/quantity.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/auth_scaffold.dart' show AuthErrorBanner;
import '../../../../core/widgets/state_views.dart';
import '../../domain/stock.dart';
import '../providers/stock_providers.dart';

/// Adds a refill, or edits one when [refillId] is given.
class RefillFormScreen extends ConsumerWidget {
  const RefillFormScreen({super.key, required this.medicineId, this.refillId});
  final String medicineId;
  final String? refillId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget body;
    if (refillId == null) {
      body = _Form(medicineId: medicineId);
    } else {
      body = ref
          .watch(refillsProvider(medicineId))
          .when(
            skipLoadingOnReload: true,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorRetryView(
              message: describeApiError(e),
              onRetry: () => ref.invalidate(refillsProvider(medicineId)),
            ),
            data: (list) {
              final found = list.where((r) => r.id == refillId);
              return found.isEmpty
                  ? const Center(child: Text(HealthStrings.refillGone))
                  : _Form(medicineId: medicineId, refill: found.first);
            },
          );
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          refillId == null ? HealthStrings.addRefill : HealthStrings.editRefill,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      body: SafeArea(child: body),
    );
  }
}

class _Form extends ConsumerStatefulWidget {
  const _Form({required this.medicineId, this.refill});
  final String medicineId;
  final Refill? refill;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _quantity;
  late final TextEditingController _notes;
  late DateTime _date;

  @override
  void initState() {
    super.initState();
    final r = widget.refill;
    _quantity = TextEditingController(
      text: r == null ? '' : formatQty(r.quantity),
    );
    _notes = TextEditingController(text: r?.notes ?? '');
    _date = r?.date ?? DateUtils.dateOnly(DateTime.now());
    Future.microtask(() {
      if (mounted) ref.read(stockActionsProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    _quantity.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(today) ? today : _date,
      firstDate: DateTime(today.year - 10),
      lastDate: today,
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await ref
        .read(stockActionsProvider.notifier)
        .saveRefill(
          widget.medicineId,
          refillId: widget.refill?.id,
          quantity: parseQty(_quantity.text)!,
          date: _date,
          notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        );
    if (!ok || !mounted) return;
    messenger.showSnackBar(
      const SnackBar(content: Text(HealthStrings.refillSaved)),
    );
    router.pop();
  }

  @override
  Widget build(BuildContext context) {
    final actions = ref.watch(stockActionsProvider);
    final saving = actions.isSaving;
    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: AppSpacing.screenPadding.add(
          const EdgeInsets.only(top: 8, bottom: 32),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTextField(
              controller: _quantity,
              hint: 'Quantity bought',
              icon: Icons.add_shopping_cart_rounded,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              validator: (v) =>
                  (parseQty(v) ?? 0) > 0 ? null : 'Enter a number above 0.',
              readOnly: saving,
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              onPressed: saving ? null : _pickDate,
              icon: const Icon(Icons.event_outlined),
              label: Text('Bought on ${formatFullDate(_date)}'),
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              controller: _notes,
              hint: 'Notes (optional)',
              icon: Icons.notes_rounded,
              inputFormatters: [LengthLimitingTextInputFormatter(300)],
              readOnly: saving,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (actions.errorMessage != null) ...[
              AuthErrorBanner(message: actions.errorMessage!),
              const SizedBox(height: AppSpacing.md),
            ],
            AppButton(
              label: HealthStrings.saveRefill,
              isLoading: saving,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}
