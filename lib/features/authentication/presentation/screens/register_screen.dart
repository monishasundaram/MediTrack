import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/auth_scaffold.dart';
import '../providers/auth_provider.dart';
import '../widgets/register_form.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(authControllerProvider.notifier).clearError();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      logoSize: 72,
      heading: AppStrings.registerHeading,
      subtitle: AppStrings.registerSubtitle,
      footer: AuthFooterLink(
        prompt: AppStrings.haveAccount,
        action: AppStrings.loginLink,
        onPressed: () => context.go(AppRoutes.login),
      ),
      child: const RegisterForm(),
    );
  }
}
