import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_error_message.dart';
import '../../core/router/app_router.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/state_views.dart';
import '../profile/domain/user_profile.dart';
import '../profile/presentation/providers/profile_provider.dart';
import '../profile/presentation/widgets/logout_button.dart';
import '../profile/presentation/widgets/menu_tile.dart';
import 'account_repository.dart';

void _say(ScaffoldMessengerState messenger, String text) =>
    messenger.showSnackBar(SnackBar(content: Text(text)));

Widget _page(BuildContext context, String title, List<Widget> children) =>
    Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(title, style: Theme.of(context).textTheme.headlineSmall),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: children,
        ),
      ),
    );

class EditProfileScreen extends ConsumerWidget {
  const EditProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider);
    return _page(context, 'Edit profile', [
      profile.when(
        loading: () => const LinearProgressIndicator(),
        error: (e, _) => ErrorRetryView(
          message: describeApiError(e),
          onRetry: () => ref.invalidate(userProfileProvider),
        ),
        data: (p) => _ProfileForm(p),
      ),
    ]);
  }
}

class _ProfileForm extends ConsumerStatefulWidget {
  const _ProfileForm(this.profile);
  final UserProfile profile;

  @override
  ConsumerState<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends ConsumerState<_ProfileForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.fullName);
  late final _phone = TextEditingController(text: widget.profile.phone);
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ref
          .read(accountRepositoryProvider)
          .updateProfile(
            _name.text.trim(),
            Validators.normalizePhone(_phone.text),
          );
      if (!mounted) return;
      ref.invalidate(userProfileProvider);
      _say(messenger, 'Profile updated.');
      context.pop();
    } catch (e) {
      _say(messenger, describeApiError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _name,
          validator: Validators.fullName,
          decoration: const InputDecoration(labelText: 'Full name'),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _phone,
          validator: Validators.phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Phone number'),
        ),
        const SizedBox(height: 12),
        Text('Email: ${widget.profile.email} (cannot be changed)'),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save changes'),
        ),
      ],
    ),
  );
}

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ref
          .read(accountRepositoryProvider)
          .changePassword(_current.text, _next.text);
      if (!mounted) return;
      _say(messenger, 'Password changed. Other sessions were signed out.');
      context.pop();
    } catch (e) {
      final wrong = e is ApiException && e.code == 'wrong_password';
      _say(
        messenger,
        wrong ? 'Your current password is not correct.' : describeApiError(e),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(
    TextEditingController controller,
    String label,
    FormFieldValidator<String> validator,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      obscureText: true,
      validator: validator,
      decoration: InputDecoration(labelText: label),
    ),
  );

  @override
  Widget build(BuildContext context) => _page(context, 'Change password', [
    Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _field(_current, 'Current password', Validators.requiredPassword),
          _field(_next, 'New password', Validators.newPassword),
          _field(
            _confirm,
            'Confirm new password',
            (v) => Validators.confirmPassword(v, _next.text),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Change password'),
          ),
        ],
      ),
    ),
  ]);
}

class _Text extends StatelessWidget {
  const _Text(this.title, this.body);
  final String title, body;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(body),
        ],
      ),
    ),
  );
}

/// A plain description of what the app does. It is not a legal policy.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) => _page(context, 'Privacy', [
    const _Text(
      'What MediTrack stores',
      'Your name, email and phone number, and the medicines, doses, '
          'appointments, documents, emergency contacts and family circles you '
          'add. A location is stored only with an emergency or location-share '
          'record that you start.',
    ),
    const _Text(
      'Who can see it',
      'Only you, unless you turn on a sharing switch inside a family circle. '
          'Each category is shared separately and can be turned off again.',
    ),
    const _Text(
      'Outside services',
      'Medicine searches send only the medicine name to RxNorm, DailyMed and '
          'openFDA. The optional AI explanation asks first, then sends that name '
          'and public reference text to an AI provider.',
    ),
    const _Text(
      'Export and deletion',
      'Exporting your data and deleting your account are not available in the '
          'app yet.',
    ),
    MenuTile(
      icon: Icons.family_restroom_rounded,
      title: 'Family sharing consent',
      subtitle: 'Open a circle to choose what you share',
      onTap: () => context.go(AppRoutes.family),
    ),
    MenuTile(
      icon: Icons.folder_shared_outlined,
      title: 'My documents',
      subtitle: 'View or delete your uploaded records',
      onTap: () => context.push(AppRoutes.healthRecords),
    ),
  ]);
}

class SecurityScreen extends ConsumerWidget {
  const SecurityScreen({super.key});

  Future<void> _everywhere(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final account = ref.read(accountRepositoryProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out on all devices?'),
        content: const Text(
          'Every signed-in device, including this one, will need the password '
          'again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign out all'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await account.logoutEverywhere();
    } catch (e) {
      _say(messenger, describeApiError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => _page(
    context,
    'Security',
    [
      const _Text(
        'How your account is protected',
        'Your sign-in token is kept in the phone\'s secure storage and expires '
            'automatically. Changing or resetting the password signs out other '
            'sessions.',
      ),
      MenuTile(
        icon: Icons.password_rounded,
        title: 'Change password',
        subtitle: 'Needs your current password',
        onTap: () => context.push(AppRoutes.changePassword),
      ),
      MenuTile(
        icon: Icons.devices_rounded,
        title: 'Sign out on all devices',
        subtitle: 'Use this if a phone is lost or shared',
        onTap: () => _everywhere(context, ref),
      ),
      const SizedBox(height: 8),
      const LogoutButton(),
    ],
  );
}
