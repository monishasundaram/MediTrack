import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/auth_scaffold.dart';
import '../../../../core/widgets/password_field.dart';
import '../../../../core/widgets/password_strength_indicator.dart';
import '../providers/auth_provider.dart';
import 'terms_checkbox.dart';

class RegisterForm extends ConsumerStatefulWidget {
  const RegisterForm({super.key});

  @override
  ConsumerState<RegisterForm> createState() => _RegisterFormState();
}

class _RegisterFormState extends ConsumerState<RegisterForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _nameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _password, _confirm]) {
      c.dispose();
    }
    for (final f in [
      _nameFocus,
      _emailFocus,
      _phoneFocus,
      _passwordFocus,
      _confirmFocus
    ]) {
      f.dispose();
    }
    super.dispose();
  }

  void _clearError() => ref.read(authControllerProvider.notifier).clearError();

  Future<void> _submit() async {
    if (ref.read(authControllerProvider).isLoading) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    await ref.read(authControllerProvider.notifier).register(
          fullName: _name.text.trim(),
          email: _email.text.trim(),
          phone: Validators.normalizePhone(_phone.text),
          password: _password.text,
        );
  }

  void _openLegal(String document) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text('$document: ${AppStrings.legalComingSoon}')));
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);

    // After a successful registration go to Profile Setup.
    ref.listen<AuthState>(authControllerProvider, (prev, next) {
      if ((prev?.isLoading ?? false) &&
          !next.isLoading &&
          next.profileSetupPending) {
        context.go(AppRoutes.profileSetup);
      }
    });

    return AutofillGroup(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTextField(
              controller: _name,
              focusNode: _nameFocus,
              hint: AppStrings.fullNameHint,
              icon: Icons.person_outline_rounded,
              keyboardType: TextInputType.name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              validator: Validators.fullName,
              readOnly: auth.isLoading,
              onChanged: (_) => _clearError(),
              onFieldSubmitted: (_) => _emailFocus.requestFocus(),
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              controller: _email,
              focusNode: _emailFocus,
              hint: AppStrings.emailHint,
              icon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              validator: Validators.email,
              readOnly: auth.isLoading,
              onChanged: (_) => _clearError(),
              onFieldSubmitted: (_) => _phoneFocus.requestFocus(),
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              controller: _phone,
              focusNode: _phoneFocus,
              hint: AppStrings.phoneHint,
              icon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.telephoneNumber],
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s\-().]')),
              ],
              validator: Validators.phone,
              readOnly: auth.isLoading,
              onChanged: (_) => _clearError(),
              onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
            ),
            const SizedBox(height: AppSpacing.md),
            PasswordField(
              controller: _password,
              focusNode: _passwordFocus,
              hint: AppStrings.passwordHint,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              validator: Validators.newPassword,
              readOnly: auth.isLoading,
              onChanged: (_) => _clearError(),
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
              readOnly: auth.isLoading,
              onChanged: (_) => _clearError(),
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: AppSpacing.md),
            TermsCheckbox(
              enabled: !auth.isLoading,
              onOpenLegal: _openLegal,
            ),
            const SizedBox(height: AppSpacing.md),
            if (auth.errorMessage != null) ...[
              AuthErrorBanner(message: auth.errorMessage!),
              const SizedBox(height: AppSpacing.md),
            ],
            AppButton(
              label: AppStrings.createAccount,
              isLoading: auth.isLoading,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
