import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/emergency.dart';
import '../providers/emergency_providers.dart';

String _contactError(Object error) {
  if (error is ApiException && error.code == 'duplicate_contact') {
    return 'This phone number is already saved.';
  }
  if (error is ApiException && error.code == 'contact_limit') {
    return 'You can save up to 10 contacts.';
  }
  return describeApiError(error);
}

class EmergencyContactsScreen extends ConsumerWidget {
  const EmergencyContactsScreen({super.key});

  Future<void> _edit(BuildContext context, [EmergencyContact? contact]) =>
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => _ContactForm(contact)));

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
    String done,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    String result = done;
    try {
      await action();
    } catch (e) {
      result = _contactError(e);
    }
    messenger.showSnackBar(SnackBar(content: Text(result)));
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    EmergencyContact contact,
  ) async {
    final controller = ref.read(emergencyContactsProvider.notifier);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete contact?'),
        content: Text('${contact.name} will no longer get your alerts.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await _run(
        context,
        () => controller.remove(contact.id),
        'Contact deleted.',
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contacts = ref.watch(emergencyContactsProvider);
    final text = Theme.of(context).textTheme;
    final surface = Theme.of(context).colorScheme.surface;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text('Emergency contacts', style: text.headlineSmall),
      ),
      body: SafeArea(
        child: contacts.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorRetryView(
            message: describeApiError(e),
            onRetry: () => ref.invalidate(emergencyContactsProvider),
          ),
          data: (list) => list.isEmpty
              ? EmptyStateView(
                  icon: Icons.contact_phone_outlined,
                  title: 'No emergency contacts',
                  message: 'Add someone you trust to alert in an emergency.',
                  actionLabel: 'Add contact',
                  onAction: () => _edit(context),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  children: [
                    for (final c in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AppCard(
                          color: surface,
                          onTap: () => _edit(context, c),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(c.phone),
                                    Text(
                                      [
                                        if (c.isPrimary) 'Primary',
                                        ?c.relationship,
                                        c.receivesAlerts
                                            ? 'Gets alerts'
                                            : 'No alerts',
                                      ].join(', '),
                                      style: text.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuButton<String>(
                                tooltip: 'Options for ${c.name}',
                                onSelected: (choice) {
                                  if (choice == 'edit') _edit(context, c);
                                  if (choice == 'delete') {
                                    _delete(context, ref, c);
                                  }
                                  if (choice == 'primary') {
                                    final controller = ref.read(
                                      emergencyContactsProvider.notifier,
                                    );
                                    _run(
                                      context,
                                      () => controller.save(c.asPrimary()),
                                      '${c.name} is now your primary contact.',
                                    );
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Edit'),
                                  ),
                                  if (!c.isPrimary)
                                    const PopupMenuItem(
                                      value: 'primary',
                                      child: Text('Set as primary'),
                                    ),
                                  const PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Delete'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      onPressed: () => _edit(context),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add contact'),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _ContactForm extends ConsumerStatefulWidget {
  const _ContactForm(this.contact);
  final EmergencyContact? contact;

  @override
  ConsumerState<_ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends ConsumerState<_ContactForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.contact?.name);
  late final _phone = TextEditingController(text: widget.contact?.phone);
  late final _relation = TextEditingController(
    text: widget.contact?.relationship,
  );
  late bool _primary = widget.contact?.isPrimary ?? false;
  late bool _alerts = widget.contact?.receivesAlerts ?? true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _relation.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    // Keeps the auto-disposed list alive while this page is saving.
    final controller = ref.read(emergencyContactsProvider.notifier);
    try {
      final relation = _relation.text.trim();
      await controller.save(
        EmergencyContact(
          id: widget.contact?.id ?? '',
          name: _name.text.trim(),
          phone: normalizePhone(_phone.text),
          relationship: relation.isEmpty ? null : relation,
          isPrimary: _primary,
          receivesAlerts: _alerts,
        ),
      );
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(const SnackBar(content: Text('Contact saved.')));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _contactError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(emergencyContactsProvider);
    final wasPrimary = widget.contact?.isPrimary ?? false;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(widget.contact == null ? 'Add contact' : 'Edit contact'),
      ),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              TextFormField(
                controller: _name,
                maxLength: 100,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Name'),
                validator: validateContactName,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone number'),
                validator: validateContactPhone,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _relation,
                maxLength: 50,
                decoration: const InputDecoration(
                  labelText: 'Relationship (optional)',
                ),
              ),
              SwitchListTile(
                title: const Text('Primary contact'),
                value: _primary,
                // Choose another contact to move the primary.
                onChanged: wasPrimary
                    ? null
                    : (v) => setState(() => _primary = v),
              ),
              SwitchListTile(
                title: const Text('Send emergency alerts to this contact'),
                value: _alerts,
                onChanged: (v) => setState(() => _alerts = v),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving…' : 'Save contact'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
