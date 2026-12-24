import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/theme/app_colors.dart';

/// Checkbox that participates in [Form] validation and shows its own error.
class TermsCheckbox extends StatefulWidget {
  const TermsCheckbox({
    super.key,
    required this.onOpenLegal,
    this.enabled = true,
  });

  final void Function(String document) onOpenLegal;
  final bool enabled;

  @override
  State<TermsCheckbox> createState() => _TermsCheckboxState();
}

class _TermsCheckboxState extends State<TermsCheckbox> {
  late final TapGestureRecognizer _terms = TapGestureRecognizer()
    ..onTap = () => widget.onOpenLegal(AppStrings.termsOfService);
  late final TapGestureRecognizer _privacy = TapGestureRecognizer()
    ..onTap = () => widget.onOpenLegal(AppStrings.privacyPolicy);

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final link = text.bodySmall?.copyWith(
      color: AppColors.secondary,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
    );

    return FormField<bool>(
      initialValue: false,
      enabled: widget.enabled,
      validator: (v) => v == true ? null : AppStrings.termsRequired,
      builder: (field) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  label: AppStrings.termsSemantics,
                  child: Checkbox(
                    value: field.value ?? false,
                    activeColor: AppColors.primary,
                    side: const BorderSide(
                      color: AppColors.secondary,
                      width: 1.5,
                    ),
                    onChanged: widget.enabled
                        ? (v) => field.didChange(v ?? false)
                        : null,
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 13),
                    child: Text.rich(
                      TextSpan(
                        style: text.bodySmall,
                        children: [
                          const TextSpan(text: AppStrings.termsPrefix),
                          TextSpan(
                            text: AppStrings.termsOfService,
                            style: link,
                            recognizer: _terms,
                          ),
                          const TextSpan(text: AppStrings.termsAnd),
                          TextSpan(
                            text: AppStrings.privacyPolicy,
                            style: link,
                            recognizer: _privacy,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (field.hasError)
              Padding(
                padding: const EdgeInsets.only(left: 12, top: 2),
                child: Text(
                  field.errorText!,
                  style: text.bodySmall?.copyWith(color: AppColors.error),
                ),
              ),
          ],
        );
      },
    );
  }
}
