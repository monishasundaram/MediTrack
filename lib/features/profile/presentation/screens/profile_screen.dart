import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/user_profile.dart';
import '../providers/profile_provider.dart';
import '../widgets/logout_button.dart';
import '../widgets/menu_tile.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(HealthStrings.profile, style: text.headlineSmall),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            // A failed profile request must not hide Settings or Log out.
            profile.when(
              skipLoadingOnReload: true,
              loading: () => const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => ErrorRetryView(
                message: describeApiError(e),
                onRetry: () => ref.invalidate(userProfileProvider),
              ),
              data: (p) => _Header(p),
            ),
            const SectionHeader('Health'),
            MenuTile(
              icon: Icons.folder_shared_outlined,
              title: 'Health Records',
              subtitle: 'Prescriptions, reports and documents',
              onTap: () => context.push(AppRoutes.healthRecords),
            ),
            MenuTile(
              icon: Icons.medical_information_outlined,
              title: 'Medicine intelligence',
              subtitle: 'Search medicine references and safety labels',
              onTap: () => context.push(AppRoutes.medicineSearch),
            ),
            MenuTile(
              icon: Icons.family_restroom_rounded,
              title: 'Family & Caregivers',
              subtitle: 'Manage circles, invitations and sharing consent',
              onTap: () => context.push(AppRoutes.family),
            ),
            MenuTile(
              icon: Icons.contact_phone_outlined,
              title: 'Emergency contacts',
              subtitle: 'People to alert in an emergency',
              onTap: () => context.push(AppRoutes.emergencyContacts),
            ),
            const SectionHeader('App'),
            MenuTile(
              icon: Icons.notifications_outlined,
              title: 'Notifications',
              subtitle: 'Open your notification inbox',
              onTap: () => context.push(AppRoutes.notifications),
            ),
            MenuTile(
              icon: Icons.cloud_sync_outlined,
              title: 'Offline sync',
              subtitle: 'Review and synchronize saved dose actions',
              onTap: () => context.push('/offline-sync'),
            ),
            MenuTile(
              icon: Icons.settings_outlined,
              title: 'Settings',
              subtitle: 'Reminders, privacy and help',
              onTap: () => context.push(AppRoutes.settings),
            ),
            const SizedBox(height: 14),
            const LogoutButton(),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.profile);
  final UserProfile profile;

  String get _initials {
    final words = profile.fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    final first = words.first.characters.first;
    final last = words.length > 1 ? words.last.characters.first : '';
    return '$first$last'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        children: [
          CircleAvatar(
            radius: 44,
            backgroundColor: AppColors.accent,
            child: Text(_initials, style: text.headlineMedium),
          ),
          const SizedBox(height: 12),
          Text(
            profile.fullName,
            style: text.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          const Divider(color: AppColors.accent),
          _Info(Icons.mail_outline_rounded, 'Email', profile.email),
          _Info(Icons.phone_outlined, 'Phone', profile.phone),
          _Info(
            Icons.calendar_today_outlined,
            'Member since',
            formatFullDate(profile.createdAt),
          ),
        ],
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.icon, this.label, this.value);
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.secondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: text.bodySmall?.copyWith(color: AppColors.secondary),
                ),
                Text(
                  value,
                  style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
