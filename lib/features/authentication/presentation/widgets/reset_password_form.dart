import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/auth_scaffold.dart';
import '../../../../core/widgets/password_field.dart';
import '../../../../core/widgets/password_strength_indicator.dart';
import '../providers/password_reset_provider.dart';

class ResetPasswordForm extends ConsumerStatefulWidget {
  const ResetPasswordForm({super.key, required this.token});
  final String token;

  @override
  ConsumerState<ResetPasswordForm> createState() => _ResetPasswordFormState();
}

class _ResetPasswordFormState extends ConsumerState<ResetPasswordForm> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    _passwordFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (ref.read(passwordResetControllerProvider).isLoading) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    await ref.read(passwordResetControllerProvider.notifier).resetPassword(
          token: widget.token,
          newPassword: _password.text,
        );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(passwordResetControllerProvider);

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PasswordField(
            controller: _password,
            focusNode: _passwordFocus,
            hint: AppStrings.newPasswordHint,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            validator: Validators.newPassword,
            readOnly: state.isLoading,
            onFieldSubmitted: (_) => _confirmFocus.requestFocus(),
          ),
          const SizedBox(height: AppSpacing.sm),
          ListenableBuilder(
            listenable: _password,
            builder: (_, _) =>
                PasswordStrengthIndicator(password: _password.text),
          ),
          const SizedBox(height: AppSpacing.md),
          PasswordField(
            controller: _confirm,
            focusNode: _confirmFocus,
            hint: AppStrings.confirmPasswordHint,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.newPassword],
            validator: (v) => Validators.confirmPassword(v, _password.text),
            readOnly: state.isLoading,
            onFieldSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (state.errorMessage != null) ...[
            AuthErrorBanner(message: state.errorMessage!),
            const SizedBox(height: AppSpacing.md),
          ],
          AppButton(
            label: AppStrings.resetPasswordButton,
            isLoading: state.isLoading,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
