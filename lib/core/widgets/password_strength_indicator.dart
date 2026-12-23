import 'package:material_ui/material_ui.dart';

import '../constants/app_strings.dart';
import '../theme/app_colors.dart';
import '../utils/password_strength.dart';

class PasswordStrengthIndicator extends StatelessWidget {
  const PasswordStrengthIndicator({super.key, required this.password});
  final String password;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final strength = PasswordStrengthEvaluator.evaluate(password);
    final level = strength.index; // empty=0 ... strong=4
    final label = switch (strength) {
      PasswordStrength.empty => '',
      PasswordStrength.weak => AppStrings.strengthWeak,
      PasswordStrength.fair => AppStrings.strengthFair,
      PasswordStrength.good => AppStrings.strengthGood,
      PasswordStrength.strong => AppStrings.strengthStrong,
    };
    final fill = level == 4 ? AppColors.primary : AppColors.secondary;

    return Semantics(
      label: level == 0
          ? AppStrings.passwordRules
          : 'Password strength: $label',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 4,
                    decoration: BoxDecoration(
                      color: i < level ? fill : AppColors.accent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                if (i < 3) const SizedBox(width: 6),
              ],
              SizedBox(
                width: 56,
                child: Text(
                  label,
                  textAlign: TextAlign.end,
                  style: text.bodySmall?.copyWith(
                    color: AppColors.secondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            AppStrings.passwordRules,
            style: text.bodySmall?.copyWith(color: AppColors.secondary),
          ),
        ],
      ),
    );
  }
}
