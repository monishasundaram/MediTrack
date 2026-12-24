import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../domain/auth_exception.dart';
import '../../../../core/widgets/auth_scaffold.dart';
import '../providers/password_reset_provider.dart';
import '../widgets/auth_status_view.dart';
import '../widgets/reset_password_form.dart';

/// Opened from the emailed link: /reset-password?token=...
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key, this.token});
  final String? token;

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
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
    final token = widget.token;
    void toLogin() => context.go(AppRoutes.login);
    void toForgot() => context.go(AppRoutes.forgotPassword);

    if (state.passwordChanged) {
      return AuthScaffold(
        heading: AppStrings.passwordUpdatedHeading,
        child: AuthStatusView(
          icon: Icons.check_rounded,
          message: AppStrings.passwordUpdatedBody,
          primaryLabel: AppStrings.backToLogin,
          onPrimary: toLogin,
        ),
      );
    }

    final missingToken = token == null || token.isEmpty;
    final failure = missingToken
        ? AuthFailure.invalidResetToken
        : state.linkFailure;
    if (failure != null) {
      final expired = failure == AuthFailure.expiredResetToken;
      return AuthScaffold(
        heading: expired
            ? AppStrings.linkExpiredHeading
            : AppStrings.linkInvalidHeading,
        child: AuthStatusView(
          icon: Icons.link_off_rounded,
          message: expired
              ? AppStrings.linkExpiredBody
              : AppStrings.linkInvalidBody,
          primaryLabel: AppStrings.requestNewLink,
          onPrimary: toForgot,
          secondaryLabel: AppStrings.backToLogin,
          onSecondary: toLogin,
        ),
      );
    }

    return AuthScaffold(
      logoSize: 72,
      heading: AppStrings.resetHeading,
      subtitle: AppStrings.resetSubtitle,
      footer: AuthFooterLink(
        action: AppStrings.backToLogin,
        onPressed: toLogin,
      ),
      child: ResetPasswordForm(token: token!),
    );
  }
}
