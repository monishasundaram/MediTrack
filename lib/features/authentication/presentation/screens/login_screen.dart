import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/constants/health_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/auth_scaffold.dart';
import '../providers/auth_provider.dart';
import '../widgets/login_form.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  @override
  void initState() {
    super.initState();
    // Drop any stale error left by another auth screen.
    Future.microtask(() {
      if (mounted) ref.read(authControllerProvider.notifier).clearError();
    });
  }

  @override
  Widget build(BuildContext context) {
    final expired = ref.watch(
      authControllerProvider.select((s) => s.sessionExpired),
    );
    return AuthScaffold(
      heading: AppStrings.loginHeading,
      subtitle: AppStrings.loginSubtitle,
      footer: AuthFooterLink(
        prompt: AppStrings.noAccount,
        action: AppStrings.registerHere,
        onPressed: () => context.push(AppRoutes.register),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (expired) ...[
            const AuthErrorBanner(message: HealthStrings.sessionExpired),
            const SizedBox(height: 16),
          ],
          const LoginForm(),
        ],
      ),
    );
  }
}
