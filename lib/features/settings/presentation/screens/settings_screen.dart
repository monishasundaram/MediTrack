import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_info.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/constants/health_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/source_launcher.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../profile/presentation/widgets/logout_button.dart';
import '../../../profile/presentation/widgets/menu_tile.dart';
import '../../../reminders/reminder_coordinator.dart';
import '../../../reminders/reminder_scheduler.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      title: Text('Settings', style: Theme.of(context).textTheme.headlineSmall),
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          const SectionHeader('Notifications and reminders'),
          const _ReminderCard(),
          const SizedBox(height: 10),
          MenuTile(
            icon: Icons.inbox_outlined,
            title: 'Notification inbox',
            subtitle: 'See your MediTrack notifications',
            onTap: () => context.push(AppRoutes.notifications),
          ),
          const SectionHeader('Emergency'),
          MenuTile(
            icon: Icons.contact_phone_outlined,
            title: 'Emergency contacts',
            subtitle: 'People to alert in an emergency',
            onTap: () => context.push(AppRoutes.emergencyContacts),
          ),
          const SectionHeader('Privacy and security'),
          MenuTile(
            icon: Icons.privacy_tip_outlined,
            title: 'Privacy',
            subtitle: 'What is stored and who can see it',
            onTap: () => context.push(AppRoutes.privacy),
          ),
          MenuTile(
            icon: Icons.lock_outline,
            title: 'Security',
            subtitle: 'Password and signed-in devices',
            onTap: () => context.push(AppRoutes.security),
          ),
          const SectionHeader('About MediTrack'),
          const _Info(
            Icons.favorite_outline,
            '${AppStrings.appName}  •  Version $appVersion',
            'MediTrack helps you manage medicines, reminders, appointments, '
                'health records and family care.',
          ),
          const _Info(
            Icons.medical_information_outlined,
            'Medical disclaimer',
            'MediTrack does not give medical advice, diagnosis or treatment. '
                'Talk to a doctor or pharmacist before changing any medicine. '
                'In an emergency, contact local emergency services.',
          ),
          const SectionHeader('Help and support'),
          const _Faq(
            'How do I get reminders?',
            'Add a medicine with its times and allow notifications above. The '
                'app schedules upcoming reminders when you sign in or return '
                'to it.',
          ),
          const _Faq(
            'Why is a reminder late?',
            'Without exact alarm access, Android may delay reminders. Battery '
                'saving settings on some phones can also delay them.',
          ),
          const _Faq(
            'Which documents can I upload?',
            'PDF, JPG and PNG files up to 10 MB.',
          ),
          const _Faq(
            'What happens when I am offline?',
            'Open Offline sync from your Profile to review saved dose actions '
                'and synchronize them.',
          ),
          const _Faq(
            'I forgot my password',
            'Log out, then tap "Forgot Password?" on the login screen.',
          ),
          Consumer(
            builder: (context, ref, _) => MenuTile(
              icon: Icons.bug_report_outlined,
              title: 'Report a problem',
              subtitle: 'Opens the MediTrack issue page in your browser',
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                var opened = false;
                try {
                  opened = await ref.read(sourceLauncherProvider)(
                    Uri.https(
                      'github.com',
                      '/monishasundaram/MediTrack/issues',
                    ),
                  );
                } catch (_) {}
                if (!opened) {
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text('Could not open the browser.'),
                    ),
                  );
                }
              },
            ),
          ),
          const SectionHeader('Account'),
          MenuTile(
            icon: Icons.edit_outlined,
            title: 'Edit profile',
            subtitle: 'Name and phone number',
            onTap: () => context.push(AppRoutes.editProfile),
          ),
          MenuTile(
            icon: Icons.password_rounded,
            title: 'Change password',
            subtitle: 'Needs your current password',
            onTap: () => context.push(AppRoutes.changePassword),
          ),
          MenuTile(
            icon: Icons.person_outline,
            title: HealthStrings.profile,
            subtitle: 'View your account details',
            onTap: () => context.go(AppRoutes.profile),
          ),
          const SizedBox(height: 8),
          const LogoutButton(),
        ],
      ),
    ),
  );
}

class _ReminderCard extends ConsumerWidget {
  const _ReminderCard();

  Future<void> _request(BuildContext context, WidgetRef ref) async {
    final scheduler = ref.read(reminderSchedulerProvider);
    final coordinator = ref.read(reminderCoordinatorProvider);
    final messenger = ScaffoldMessenger.of(context);
    final wasDenied =
        ref.read(reminderPermissionProvider).value == ReminderPermission.denied;
    var stillDenied = false;
    try {
      await scheduler.requestPermission();
      // Android stops showing its prompt after repeated refusals, and the
      // request then returns without changing anything.
      stillDenied =
          wasDenied &&
          await scheduler.permission() == ReminderPermission.denied;
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text(HealthStrings.remindersSettingsHint)),
      );
    }
    if (context.mounted) ref.invalidate(reminderPermissionProvider);
    await coordinator.sync();
    if (stillDenied && context.mounted) await _showSettingsHelp(context);
  }

  Future<void> _showSettingsHelp(BuildContext context) => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Notifications are still off'),
      content: const SingleChildScrollView(
        child: Text(
          'Android may not show the permission prompt again. To turn '
          'reminders on, open your phone\'s Settings, then Apps, MediTrack, '
          'Notifications, and allow notifications.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('OK'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final permission = ref.watch(reminderPermissionProvider);
    final value = permission.value;
    final (notifications, alarms) = switch (value) {
      ReminderPermission.granted => ('Allowed', 'Enabled'),
      ReminderPermission.inexact => ('Allowed', 'Not enabled'),
      ReminderPermission.denied => ('Not allowed', 'Unavailable'),
      ReminderPermission.unsupported => ('Unavailable', 'Unavailable'),
      null => ('Checking…', 'Checking…'),
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StatusRow('Notification permission', notifications),
          const SizedBox(height: 8),
          _StatusRow('Exact alarms', alarms),
          if (value == ReminderPermission.denied ||
              value == ReminderPermission.inexact) ...[
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => _request(context, ref),
              child: Text(
                value == ReminderPermission.denied
                    ? 'Allow notifications'
                    : 'Allow exact alarms',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label)),
      const SizedBox(width: 12),
      Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
    ],
  );
}

class _Info extends StatelessWidget {
  const _Info(this.icon, this.title, this.body);
  final IconData icon;
  final String title, body;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.secondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(body),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Faq extends StatelessWidget {
  const _Faq(this.question, this.answer);
  final String question, answer;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: AppCard(
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(question),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [Text(answer)],
      ),
    ),
  );
}
