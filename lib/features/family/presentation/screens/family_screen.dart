import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_error_message.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../profile/presentation/providers/profile_provider.dart';
import '../providers/family_provider.dart';

class FamilyScreen extends ConsumerWidget {
  const FamilyScreen({super.key});

  Future<void> _createCircle(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create family circle'),
        content: TextField(
          controller: controller,
          maxLength: 80,
          decoration: const InputDecoration(labelText: 'Circle name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.length < 2) return;
    try {
      await ref.read(familyRepositoryProvider).createCircle(name);
      ref.invalidate(familyCirclesProvider);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(describeApiError(error))));
      }
    }
  }

  Future<void> _acceptInvitation(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final token = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Accept family invitation'),
        content: TextField(
          controller: controller,
          minLines: 2,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Invitation code',
            hintText: 'Paste the secure code shared with you',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Accept'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (token == null || token.isEmpty) return;
    final code = token.replaceAll(RegExp(r'\s'), '');
    try {
      await ref.read(familyRepositoryProvider).acceptInvitation(code);
      ref.invalidate(familyCirclesProvider);
      ref.invalidate(familyPendingInvitationsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You joined the family circle.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(describeApiError(error))));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final circles = ref.watch(familyCirclesProvider);
    final pending = ref.watch(familyPendingInvitationsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Family & Caregivers')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _createCircle(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('New circle'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      // The tab stays alive, so pull down to fetch new invitations.
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(familyCirclesProvider);
          ref.invalidate(familyPendingInvitationsProvider);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
          children: [
            const Text(
              'Share care, not passwords. Your health records stay private until you choose what to share.',
            ),
            const SizedBox(height: 16),
            pending.when(
              loading: () => const LinearProgressIndicator(),
              error: (_, _) => const SizedBox.shrink(),
              data: (items) => items.isEmpty
                  ? const SizedBox.shrink()
                  : AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Invitations waiting for you',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          for (final item in items)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                item['email'] as String? ?? 'Family invitation',
                              ),
                              subtitle: Text(
                                'Role: ${item['role']} · ${item['status']}',
                              ),
                              trailing: IconButton(
                                tooltip: 'Enter invitation code',
                                icon: const Icon(Icons.key_rounded),
                                onPressed: () =>
                                    _acceptInvitation(context, ref),
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 12),
            circles.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => ErrorRetryView(
                message: describeApiError(error),
                onRetry: () => ref.invalidate(familyCirclesProvider),
              ),
              data: (items) => items.isEmpty
                  ? AppCard(
                      child: Column(
                        children: [
                          const Icon(
                            Icons.family_restroom_rounded,
                            size: 44,
                            color: AppColors.secondary,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No family circles yet',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Create a circle to invite a caregiver or family member.',
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () => _createCircle(context, ref),
                            icon: const Icon(Icons.add),
                            label: const Text('Create circle'),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        for (final circle in items)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: AppCard(
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => FamilyCircleScreen(
                                    circleId: circle['id'] as String,
                                    circleName: circle['name'] as String,
                                    role: circle['role'] as String? ?? 'VIEWER',
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const CircleAvatar(
                                    backgroundColor: AppColors.accent,
                                    child: Icon(
                                      Icons.groups_rounded,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          circle['name'] as String,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                        Text(
                                          '${circle['member_count']} members · ${circle['role']}',
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right_rounded),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _acceptInvitation(context, ref),
              icon: const Icon(Icons.mail_outline_rounded),
              label: const Text('Enter invitation code'),
            ),
          ],
        ),
      ),
    );
  }
}

enum _CircleAction { rename, details, delete, leave }

class FamilyCircleScreen extends ConsumerWidget {
  const FamilyCircleScreen({
    super.key,
    required this.circleId,
    required this.circleName,
    required this.role,
  });

  final String circleId;
  final String circleName;
  final String role;

  /// Runs a change, shows any failure, and reports whether it worked.
  Future<bool> _attempt(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      return true;
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(describeApiError(error))));
      return false;
    }
  }

  Future<bool> _confirm(
    BuildContext context,
    String title,
    String body,
    String action,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    String current,
  ) async {
    var value = current;
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit circle name'),
        content: TextFormField(
          initialValue: current,
          maxLength: 80,
          autofocus: true,
          onChanged: (v) => value = v,
          decoration: const InputDecoration(labelText: 'Circle name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, value.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (name == null || name.length < 2 || !context.mounted) return;
    final repo = ref.read(familyRepositoryProvider);
    if (await _attempt(context, () => repo.renameCircle(circleId, name))) {
      ref.invalidate(familyCirclesProvider);
    }
  }

  Future<void> _closeCircle(
    BuildContext context,
    WidgetRef ref, {
    required bool delete,
  }) async {
    final ok = await _confirm(
      context,
      delete ? 'Delete this circle?' : 'Leave this circle?',
      delete
          ? 'This circle closes for everyone and cannot be restored in the '
                'app. Its records are retained for the audit history. '
                'Accounts and each person\'s own health records are kept.'
          : 'You will stop seeing this circle and sharing with it. Your own '
                'health records are kept.',
      delete ? 'Delete' : 'Leave',
    );
    if (!ok || !context.mounted) return;
    final repo = ref.read(familyRepositoryProvider);
    final navigator = Navigator.of(context);
    final done = await _attempt(
      context,
      () => delete ? repo.deleteCircle(circleId) : repo.leaveCircle(circleId),
    );
    if (!done || !context.mounted) return;
    ref.invalidate(familyCirclesProvider);
    navigator.pop();
  }

  Future<void> _editDependent(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> item,
  ) async {
    var name = item['full_name'] as String;
    var relation = item['relationship_label'] as String;
    var allergies = item['allergies'] as String? ?? '';
    Widget field(String label, String initial, ValueChanged<String> changed) =>
        TextFormField(
          initialValue: initial,
          onChanged: changed,
          decoration: InputDecoration(labelText: label),
        );
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit dependent'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              field('Full name', name, (v) => name = v),
              field('Relationship', relation, (v) => relation = v),
              field('Allergies (optional)', allergies, (v) => allergies = v),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (save != true || !context.mounted) return;
    final repo = ref.read(familyRepositoryProvider);
    final done = await _attempt(
      context,
      () => repo.updateDependent(circleId, item['id'] as String, {
        'full_name': name.trim(),
        'relationship_label': relation.trim(),
        'allergies': allergies.trim().isEmpty ? null : allergies.trim(),
      }),
    );
    if (done) ref.invalidate(familyDependentsProvider(circleId));
  }

  Future<void> _removeDependent(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> item,
  ) async {
    final ok = await _confirm(
      context,
      'Remove dependent?',
      'The profile for ${item['full_name']} will be deleted.',
      'Remove',
    );
    if (!ok || !context.mounted) return;
    final repo = ref.read(familyRepositoryProvider);
    final done = await _attempt(
      context,
      () => repo.deleteDependent(circleId, item['id'] as String),
    );
    if (done) ref.invalidate(familyDependentsProvider(circleId));
  }

  Future<void> _invite(BuildContext context, WidgetRef ref) async {
    final email = TextEditingController();
    var selectedRole = 'VIEWER';
    var viewMeds = false;
    var manageMeds = false;
    var viewAppointments = false;
    var manageAppointments = false;
    var viewDocuments = false;
    var viewDependents = false;
    var viewAdherence = false;
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Invite a caregiver'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Account email'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedRole,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: const [
                    DropdownMenuItem(value: 'VIEWER', child: Text('Viewer')),
                    DropdownMenuItem(
                      value: 'CAREGIVER',
                      child: Text('Caregiver'),
                    ),
                  ],
                  onChanged: (value) =>
                      setLocal(() => selectedRole = value ?? 'VIEWER'),
                ),
                const Divider(height: 24),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: viewMeds,
                  title: const Text('View medications'),
                  onChanged: (v) => setLocal(() {
                    viewMeds = v ?? false;
                    if (!viewMeds) manageMeds = false;
                  }),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: manageMeds,
                  title: const Text('Manage medications'),
                  onChanged: viewMeds
                      ? (v) => setLocal(() => manageMeds = v ?? false)
                      : null,
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: viewAppointments,
                  title: const Text('View appointments'),
                  onChanged: (v) => setLocal(() {
                    viewAppointments = v ?? false;
                    if (!viewAppointments) manageAppointments = false;
                  }),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: manageAppointments,
                  title: const Text('Manage appointments'),
                  onChanged: viewAppointments
                      ? (v) => setLocal(() => manageAppointments = v ?? false)
                      : null,
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: viewDocuments,
                  title: const Text('View document details'),
                  onChanged: (v) => setLocal(() => viewDocuments = v ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: viewDependents,
                  title: const Text('View dependent profiles'),
                  onChanged: (v) => setLocal(() => viewDependents = v ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: viewAdherence,
                  title: const Text('View adherence'),
                  onChanged: (v) => setLocal(() => viewAdherence = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, {
                'email': email.text.trim(),
                'role': selectedRole,
                'permissions': {
                  'can_view_medications': viewMeds,
                  'can_manage_medications': manageMeds,
                  'can_view_appointments': viewAppointments,
                  'can_manage_appointments': manageAppointments,
                  'can_view_documents': viewDocuments,
                  'can_view_dependents': viewDependents,
                  'can_view_adherence': viewAdherence,
                },
              }),
              child: const Text('Create invitation'),
            ),
          ],
        ),
      ),
    );
    email.dispose();
    if (data == null || (data['email'] as String).isEmpty) return;
    try {
      final result = await ref
          .read(familyRepositoryProvider)
          .invite(
            circleId: circleId,
            email: data['email'] as String,
            role: data['role'] as String,
            permissions: data['permissions'] as Map<String, dynamic>,
          );
      ref.invalidate(familyInvitationsProvider(circleId));
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Invitation created'),
            content: SelectableText(
              'Share this one-time invitation code with ${data['email']}:\n\n${result['token']}\n\nIt expires at ${result['expires_at']}. The code is shown only once.',
            ),
            actions: [
              TextButton(
                onPressed: () => Clipboard.setData(
                  ClipboardData(text: result['token'] as String),
                ),
                child: const Text('Copy code'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(describeApiError(error))));
      }
    }
  }

  Future<void> _editMember(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> member,
  ) async {
    var viewMeds = member['can_view_medications'] as bool;
    var manageMeds =
        member['role'] != 'VIEWER' && member['can_manage_medications'] as bool;
    var viewAppointments = member['can_view_appointments'] as bool;
    var manageAppointments =
        member['role'] != 'VIEWER' && member['can_manage_appointments'] as bool;
    var viewDocuments = member['can_view_documents'] as bool;
    var viewDependents = member['can_view_dependents'] as bool;
    var viewAdherence = member['can_view_adherence'] as bool;
    final permissions = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Permissions for ${member['full_name']}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: viewMeds,
                  title: const Text('View medications'),
                  onChanged: (v) => setLocal(() {
                    viewMeds = v ?? false;
                    if (!viewMeds) manageMeds = false;
                  }),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: manageMeds,
                  title: const Text('Manage medications'),
                  onChanged: viewMeds && member['role'] != 'VIEWER'
                      ? (v) => setLocal(() => manageMeds = v ?? false)
                      : null,
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: viewAppointments,
                  title: const Text('View appointments'),
                  onChanged: (v) => setLocal(() {
                    viewAppointments = v ?? false;
                    if (!viewAppointments) manageAppointments = false;
                  }),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: manageAppointments,
                  title: const Text('Manage appointments'),
                  onChanged: viewAppointments && member['role'] != 'VIEWER'
                      ? (v) => setLocal(() => manageAppointments = v ?? false)
                      : null,
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: viewDocuments,
                  title: const Text('View document details'),
                  onChanged: (v) => setLocal(() => viewDocuments = v ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: viewDependents,
                  title: const Text('View dependent profiles'),
                  onChanged: (v) => setLocal(() => viewDependents = v ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: viewAdherence,
                  title: const Text('View adherence'),
                  onChanged: (v) => setLocal(() => viewAdherence = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, {
                'can_view_medications': viewMeds,
                'can_manage_medications': manageMeds,
                'can_view_appointments': viewAppointments,
                'can_manage_appointments': manageAppointments,
                'can_view_documents': viewDocuments,
                'can_view_dependents': viewDependents,
                'can_view_adherence': viewAdherence,
              }),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (permissions == null) return;
    try {
      await ref
          .read(familyRepositoryProvider)
          .updateMember(circleId, member['id'] as String, permissions);
      ref.invalidate(familyMembersProvider(circleId));
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(describeApiError(error))));
      }
    }
  }

  Future<void> _removeMember(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> member,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove member?'),
        content: Text(
          '${member['full_name']} will lose access to this circle. Their records will not be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(familyRepositoryProvider)
          .removeMember(circleId, member['id'] as String);
      ref.invalidate(familyMembersProvider(circleId));
      ref.invalidate(familySharedMedicationsProvider(circleId));
      ref.invalidate(familySharedAppointmentsProvider(circleId));
      ref.invalidate(familySharedAdherenceProvider(circleId));
      ref.invalidate(familySharedDocumentsProvider(circleId));
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(describeApiError(error))));
      }
    }
  }

  Future<void> _createDependent(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    final relation = TextEditingController();
    final allergy = TextEditingController();
    final data = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add dependent profile'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Full name'),
            ),
            TextField(
              controller: relation,
              decoration: const InputDecoration(labelText: 'Relationship'),
            ),
            TextField(
              controller: allergy,
              decoration: const InputDecoration(
                labelText: 'Allergies (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (data == true &&
        name.text.trim().length >= 2 &&
        relation.text.trim().length >= 2) {
      try {
        await ref.read(familyRepositoryProvider).createDependent(circleId, {
          'full_name': name.text.trim(),
          'relationship_label': relation.text.trim(),
          'allergies': allergy.text.trim().isEmpty ? null : allergy.text.trim(),
        });
        ref.invalidate(familyDependentsProvider(circleId));
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(describeApiError(error))));
        }
      }
    }
    name.dispose();
    relation.dispose();
    allergy.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(familyMembersProvider(circleId));
    final circle = ref
        .watch(familyCirclesProvider)
        .value
        ?.where((c) => c['id'] == circleId)
        .firstOrNull;
    final title = circle?['name'] as String? ?? circleName;
    final dependents = ref.watch(familyDependentsProvider(circleId));
    final profile = ref.watch(userProfileProvider);
    final isOwner = role == 'OWNER';
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          PopupMenuButton<_CircleAction>(
            tooltip: 'Circle options',
            onSelected: (action) {
              switch (action) {
                case _CircleAction.rename:
                  _rename(context, ref, title);
                case _CircleAction.details:
                  showDialog<void>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(title),
                      content: Text(
                        'Your role: $role\n'
                        'Members: ${circle?['member_count'] ?? '-'}\n'
                        'Created: ${(circle?['created_at'] as String? ?? '-').split('T').first}',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  );
                case _CircleAction.delete:
                  _closeCircle(context, ref, delete: true);
                case _CircleAction.leave:
                  _closeCircle(context, ref, delete: false);
              }
            },
            itemBuilder: (_) => [
              if (isOwner)
                const PopupMenuItem(
                  value: _CircleAction.rename,
                  child: Text('Edit circle name'),
                ),
              const PopupMenuItem(
                value: _CircleAction.details,
                child: Text('Circle details'),
              ),
              if (isOwner)
                const PopupMenuItem(
                  value: _CircleAction.delete,
                  child: Text('Delete circle'),
                )
              else
                const PopupMenuItem(
                  value: _CircleAction.leave,
                  child: Text('Leave circle'),
                ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (isOwner)
            FilledButton.icon(
              onPressed: () => _invite(context, ref),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Invite member'),
            ),
          const SizedBox(height: 16),
          Text('Members', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          members.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => ErrorRetryView(
              message: describeApiError(error),
              onRetry: () => ref.invalidate(familyMembersProvider(circleId)),
            ),
            data: (items) => AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final member in items)
                    ListTile(
                      leading: CircleAvatar(
                        backgroundColor: AppColors.accent,
                        child: Text(
                          (member['full_name'] as String? ?? '?')
                              .substring(0, 1)
                              .toUpperCase(),
                        ),
                      ),
                      title: Text(member['full_name'] as String? ?? 'Member'),
                      subtitle: Text('${member['role']} · ${member['email']}'),
                      trailing: isOwner && member['role'] != 'OWNER'
                          ? PopupMenuButton<String>(
                              onSelected: (action) {
                                if (action == 'permissions') {
                                  _editMember(context, ref, member);
                                }
                                if (action == 'remove') {
                                  _removeMember(context, ref, member);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'permissions',
                                  child: Text('Edit permissions'),
                                ),
                                PopupMenuItem(
                                  value: 'remove',
                                  child: Text('Remove member'),
                                ),
                              ],
                            )
                          : null,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Your sharing consent',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          const Text(
            'You control whether your own health information is shared. Turning a switch off revokes access.',
          ),
          profile.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => const SizedBox.shrink(),
            data: (person) => members.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (items) {
                Map<String, dynamic>? mine;
                for (final item in items) {
                  if (item['user_id'] == person.id) {
                    mine = item;
                    break;
                  }
                }
                final myMembership = mine;
                if (myMembership == null) {
                  return const Text('Your membership is not active.');
                }
                return AppCard(
                  child: Column(
                    children: [
                      _ConsentSwitch(
                        label: 'Medications',
                        value: myMembership['share_medications'] as bool,
                        onChanged: (v) => _saveConsent(
                          context,
                          ref,
                          myMembership,
                          v,
                          'share_medications',
                        ),
                      ),
                      _ConsentSwitch(
                        label: 'Appointments',
                        value: myMembership['share_appointments'] as bool,
                        onChanged: (v) => _saveConsent(
                          context,
                          ref,
                          myMembership,
                          v,
                          'share_appointments',
                        ),
                      ),
                      _ConsentSwitch(
                        label: 'Document details',
                        value: myMembership['share_documents'] as bool,
                        onChanged: (v) => _saveConsent(
                          context,
                          ref,
                          myMembership,
                          v,
                          'share_documents',
                        ),
                      ),
                      _ConsentSwitch(
                        label: 'Adherence summary',
                        value: myMembership['share_adherence'] as bool,
                        onChanged: (v) => _saveConsent(
                          context,
                          ref,
                          myMembership,
                          v,
                          'share_adherence',
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Dependent profiles',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              if (isOwner)
                IconButton(
                  tooltip: 'Add dependent',
                  onPressed: () => _createDependent(context, ref),
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
            ],
          ),
          dependents.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => ErrorRetryView(
              message: describeApiError(error),
              onRetry: () => ref.invalidate(familyDependentsProvider(circleId)),
            ),
            data: (items) => items.isEmpty
                ? const Text('No dependent profiles added.')
                : AppCard(
                    child: Column(
                      children: [
                        for (final item in items)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(
                              Icons.child_care_rounded,
                              color: AppColors.secondary,
                            ),
                            title: Text(item['full_name'] as String),
                            subtitle: Text(
                              '${item['relationship_label']}${(item['allergies'] as String?)?.isNotEmpty == true ? ' · Allergies recorded' : ''}',
                            ),
                            trailing: isOwner
                                ? PopupMenuButton<String>(
                                    onSelected: (action) => action == 'edit'
                                        ? _editDependent(context, ref, item)
                                        : _removeDependent(context, ref, item),
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'edit',
                                        child: Text('Edit'),
                                      ),
                                      PopupMenuItem(
                                        value: 'remove',
                                        child: Text('Remove'),
                                      ),
                                    ],
                                  )
                                : null,
                          ),
                      ],
                    ),
                  ),
          ),
          if (isOwner) ...[
            const SizedBox(height: 20),
            Text('Invitations', style: Theme.of(context).textTheme.titleLarge),
            Consumer(
              builder: (context, ref, _) => ref
                  .watch(familyInvitationsProvider(circleId))
                  .when(
                    loading: () => const LinearProgressIndicator(),
                    error: (error, _) => ErrorRetryView(
                      message: describeApiError(error),
                      onRetry: () =>
                          ref.invalidate(familyInvitationsProvider(circleId)),
                    ),
                    data: (items) => items.isEmpty
                        ? const Text('No invitations created.')
                        : AppCard(
                            child: Column(
                              children: [
                                for (final item in items)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(item['email'] as String),
                                    subtitle: Text(
                                      '${item['role']} · ${item['status']}',
                                    ),
                                    trailing:
                                        isOwner && item['status'] == 'Pending'
                                        ? IconButton(
                                            tooltip: 'Revoke invitation',
                                            icon: const Icon(
                                              Icons.link_off_rounded,
                                            ),
                                            onPressed: () async {
                                              try {
                                                await ref
                                                    .read(
                                                      familyRepositoryProvider,
                                                    )
                                                    .revokeInvitation(
                                                      circleId,
                                                      item['id'] as String,
                                                    );
                                                ref.invalidate(
                                                  familyInvitationsProvider(
                                                    circleId,
                                                  ),
                                                );
                                              } catch (error) {
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(
                                                    context,
                                                  ).showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        describeApiError(error),
                                                      ),
                                                    ),
                                                  );
                                                }
                                              }
                                            },
                                          )
                                        : null,
                                  ),
                              ],
                            ),
                          ),
                  ),
            ),
          ],
          const SizedBox(height: 20),
          Text(
            'Shared health overview',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const Text(
            'Entries marked "You" are your own records, visible to you even '
            'when your switches are off. Others see them only if you share.',
          ),
          const SizedBox(height: 8),
          _SharedOverview(circleId: circleId),
        ],
      ),
    );
  }

  Future<void> _saveConsent(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> member,
    bool value,
    String field,
  ) async {
    final consent = {
      'share_medications': member['share_medications'] as bool,
      'share_appointments': member['share_appointments'] as bool,
      'share_documents': member['share_documents'] as bool,
      'share_adherence': member['share_adherence'] as bool,
    }..[field] = value;
    try {
      await ref.read(familyRepositoryProvider).updateConsent(circleId, consent);
      ref.invalidate(familyMembersProvider(circleId));
      ref.invalidate(familySharedMedicationsProvider(circleId));
      ref.invalidate(familySharedAppointmentsProvider(circleId));
      ref.invalidate(familySharedAdherenceProvider(circleId));
      ref.invalidate(familySharedDocumentsProvider(circleId));
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(describeApiError(error))));
      }
    }
  }
}

class _ConsentSwitch extends StatelessWidget {
  const _ConsentSwitch({
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    value: value,
    activeTrackColor: AppColors.secondary,
    onChanged: onChanged,
  );
}

class _SharedOverview extends ConsumerWidget {
  const _SharedOverview({required this.circleId});
  final String circleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meds = ref.watch(familySharedMedicationsProvider(circleId));
    final appointments = ref.watch(familySharedAppointmentsProvider(circleId));
    final adherence = ref.watch(familySharedAdherenceProvider(circleId));
    final documents = ref.watch(familySharedDocumentsProvider(circleId));
    final myId = ref.watch(userProfileProvider).value?.id;
    String owner(Map<String, dynamic> item) =>
        item['owner_user_id'] == myId ? 'You' : '${item['owner_name']}';
    return Column(
      children: [
        _SharedDataCard(
          title: 'Shared medications',
          value: meds,
          titleFor: (item) => item['name'] as String? ?? 'Medication',
          subtitleFor: (item) =>
              '${owner(item)} · ${item['dosage']} · ${(item['schedules'] as List? ?? const []).join(', ')}',
          emptyText: 'No medication details have been shared.',
        ),
        const SizedBox(height: 8),
        _SharedDataCard(
          title: 'Shared appointments',
          value: appointments,
          titleFor: (item) => item['title'] as String? ?? 'Appointment',
          subtitleFor: (item) =>
              '${owner(item)} · ${item['starts_at']} · ${item['status']}',
          emptyText: 'No appointment details have been shared.',
        ),
        const SizedBox(height: 8),
        _SharedDataCard(
          title: 'Shared document details',
          value: documents,
          titleFor: (item) => item['title'] as String? ?? 'Health document',
          subtitleFor: (item) => '${owner(item)} · ${item['category']}',
          emptyText: 'No document details have been shared.',
        ),
        const SizedBox(height: 8),
        _SharedDataCard(
          title: 'Adherence summaries',
          value: adherence,
          titleFor: (item) => item['user_id'] == myId
              ? 'You'
              : item['full_name'] as String? ?? 'Member',
          subtitleFor: (item) =>
              '${item['taken']}/${item['scheduled']} taken · ${item['adherence_percent']}%',
          emptyText: 'No adherence summaries have been shared.',
        ),
      ],
    );
  }
}

class _SharedDataCard extends StatelessWidget {
  const _SharedDataCard({
    required this.title,
    required this.value,
    required this.titleFor,
    required this.subtitleFor,
    required this.emptyText,
  });

  final String title;
  final AsyncValue<List<Map<String, dynamic>>> value;
  final String Function(Map<String, dynamic>) titleFor;
  final String Function(Map<String, dynamic>) subtitleFor;
  final String emptyText;

  @override
  Widget build(BuildContext context) => value.when(
    loading: () => AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          const LinearProgressIndicator(),
        ],
      ),
    ),
    error: (error, _) => AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(describeApiError(error)),
        ],
      ),
    ),
    data: (items) => AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (items.isEmpty) Text(emptyText),
          for (final item in items.take(5))
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(titleFor(item)),
              subtitle: Text(subtitleFor(item)),
            ),
          if (items.length > 5) Text('+ ${items.length - 5} more'),
        ],
      ),
    ),
  );
}
