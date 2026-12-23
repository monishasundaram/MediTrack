import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/auth_scaffold.dart';
import '../providers/password_reset_provider.dart';
import '../widgets/auth_status_view.dart';
import '../widgets/forgot_password_form.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(passwordResetControllerProvider.notifier).reset();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(passwordResetControllerProvider);
    void toLogin() => context.go(AppRoutes.login);

    if (state.emailSent) {
      return AuthScaffold(
        heading: AppStrings.emailSentHeading,
        child: AuthStatusView(
          icon: Icons.mark_email_read_outlined,
          message: AppStrings.emailSentBody(state.submittedEmail),
          primaryLabel: AppStrings.backToLogin,
          onPrimary: toLogin,
          secondaryLabel: AppStrings.useDifferentEmail,
          onSecondary: () =>
              ref.read(passwordResetControllerProvider.notifier).reset(),
        ),
      );
    }

    return AuthScaffold(
      heading: AppStrings.forgotHeading,
      subtitle: AppStrings.forgotSubtitle,
      footer: AuthFooterLink(
        action: AppStrings.backToLogin,
        onPressed: toLogin,
      ),
      child: const ForgotPasswordForm(),
    );
  }
}
