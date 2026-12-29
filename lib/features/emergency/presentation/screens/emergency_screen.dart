import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/emergency_config.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/emergency.dart';
import '../providers/emergency_providers.dart';

class EmergencyScreen extends ConsumerStatefulWidget {
  const EmergencyScreen({super.key});

  @override
  ConsumerState<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends ConsumerState<EmergencyScreen> {
  String _status = 'Ready. Nothing is sent until you confirm.';
  LocationFix? _fix;
  bool _busy = false;

  /// Completes when the user will not wait for the location.
  Completer<LocationResult>? _skip;

  void _say(String status) {
    if (mounted) setState(() => _status = status);
  }

  Future<bool> _open(Uri uri) async {
    try {
      return await ref.read(deviceLauncherProvider)(uri);
    } catch (_) {
      return false;
    }
  }

  Future<void> _call(String name, String number) async {
    if (_busy) return;
    final recorder = ref.read(alertRecorderProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Call $number?'),
        content: Text(
          '$name\n\nYour phone\'s dialer will open. Press call there to connect.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Open dialer'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    final opened = confirmed == true && await _open(telUri(number));
    final status = confirmed != true
        ? AlertStatus.cancelled
        : opened
        ? AlertStatus.callDialerOpened
        : AlertStatus.failed;
    _say(switch (status) {
      AlertStatus.cancelled => 'Call cancelled.',
      AlertStatus.callDialerOpened =>
        'Dialer opened. Press call there to connect.',
      _ => 'Could not open the dialer. Dial $number yourself.',
    });
    unawaited(
      recorder.record(
        AlertRecord(
          id: newAlertId(),
          type: AlertType.call,
          status: status,
          message: 'Call to $name ($number)',
          createdAt: DateTime.now(),
          recipients: [Recipient(name, number)],
          failureReason: status == AlertStatus.failed
              ? 'The phone dialer could not be opened.'
              : null,
        ),
      ),
    );
  }

  /// [only] limits the message to one chosen contact.
  Future<void> _compose(AlertType type, [EmergencyContact? only]) async {
    if (_busy) return;
    final contacts = ref.read(emergencyContactsProvider);
    if (contacts.value == null && contacts.isLoading) {
      _say('Still loading your contacts. You can call 112 now.');
      return;
    }
    final recipients = [
      if (only != null)
        Recipient(only.name, only.phone)
      else
        for (final c in contacts.value ?? const <EmergencyContact>[])
          if (c.receivesAlerts) Recipient(c.name, c.phone),
    ];
    if (recipients.isEmpty) {
      await _askForContacts();
      return;
    }

    final recorder = ref.read(alertRecorderProvider);
    final location = ref.read(locationServiceProvider);
    final skip = Completer<LocationResult>();
    setState(() {
      _busy = true;
      _skip = skip;
      _status = 'Getting your location…';
    });
    final result = await Future.any([location.current(), skip.future]);
    if (!mounted) return;
    setState(() {
      _skip = null;
      _fix = result.fix;
      _status = 'Check the message before continuing.';
    });

    final message = buildEmergencyMessage(
      type,
      senderName: ref.read(senderNameProvider).value ?? '',
      fix: result.fix,
    );
    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(
          type == AlertType.sms ? 'Send emergency alert?' : 'Share location?',
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('To', style: TextStyle(fontWeight: FontWeight.w600)),
              for (final r in recipients) Text('${r.name} (${r.phone})'),
              const SizedBox(height: 12),
              const Text(
                'Message',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(message),
              if (result.problem != null) ...[
                const SizedBox(height: 12),
                Text(result.problem!.message),
                if (result.problem == LocationProblem.deniedForever ||
                    result.problem == LocationProblem.serviceOff)
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, 'settings'),
                    child: const Text('Open settings'),
                  ),
              ],
              const SizedBox(height: 12),
              const Text('Your SMS app opens next. You press send there.'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'open'),
            child: const Text('Open SMS app'),
          ),
        ],
      ),
    );
    if (!mounted) return;

    if (choice == 'settings') {
      await location.openSettings(result.problem!);
      if (!mounted) return;
      setState(() => _busy = false);
      _say('Nothing was sent. Fix location, then try again.');
      return;
    }

    final opened =
        choice == 'open' &&
        await _open(smsUri([for (final r in recipients) r.phone], message));
    final status = choice != 'open'
        ? AlertStatus.cancelled
        : opened
        ? AlertStatus.smsComposerOpened
        : AlertStatus.failed;
    unawaited(
      recorder.record(
        AlertRecord(
          id: newAlertId(),
          type: type,
          status: status,
          message: message,
          createdAt: DateTime.now(),
          recipients: recipients,
          fix: result.fix,
          failureReason: status == AlertStatus.failed
              ? 'No SMS app could be opened.'
              : null,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    _say(switch (status) {
      AlertStatus.cancelled => 'Cancelled. Nothing was sent.',
      AlertStatus.smsComposerOpened =>
        'SMS app opened. Press send there to send the message.',
      _ => 'Could not open an SMS app. Call your contact instead.',
    });
    if (status == AlertStatus.failed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('No SMS app found.'),
          action: SnackBarAction(
            label: 'Copy message',
            onPressed: () => Clipboard.setData(ClipboardData(text: message)),
          ),
        ),
      );
    }
  }

  Future<void> _askForContacts() async {
    final add = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('No contacts to alert'),
        content: const Text(
          'Add an emergency contact, or turn on alerts for one. You can still '
          'call ${EmergencyConfig.emergencyNumber}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Close'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Manage contacts'),
          ),
        ],
      ),
    );
    if (add == true && mounted) {
      await context.push(AppRoutes.emergencyContacts);
    }
  }

  @override
  Widget build(BuildContext context) {
    final contacts = ref.watch(emergencyContactsProvider);
    final name = ref.watch(senderNameProvider).value ?? '';
    final text = Theme.of(context).textTheme;
    final surface = Theme.of(context).colorScheme.surface;
    final list = contacts.value ?? const <EmergencyContact>[];
    final primary = list.where((c) => c.isPrimary).firstOrNull;
    final fix = _fix;
    final red = FilledButton.styleFrom(
      backgroundColor: AppColors.error,
      foregroundColor: AppColors.surface,
    );

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text('Emergency assistance', style: text.headlineSmall),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            // Calling never waits for the network or for contacts.
            FilledButton.icon(
              style: red,
              onPressed: () => _call(
                EmergencyConfig.emergencyServiceName,
                EmergencyConfig.emergencyNumber,
              ),
              icon: const Icon(Icons.call_rounded),
              label: const Text('Call ${EmergencyConfig.emergencyNumber}'),
            ),
            const SizedBox(height: 10),
            if (primary != null) ...[
              FilledButton.icon(
                onPressed: () => _call(primary.name, primary.phone),
                icon: const Icon(Icons.phone_in_talk_rounded),
                label: Text('Call ${primary.name}'),
              ),
              const SizedBox(height: 10),
            ],
            FilledButton.icon(
              style: red,
              onPressed: _busy ? null : () => _compose(AlertType.sms),
              icon: const Icon(Icons.sms_rounded),
              label: const Text('Send emergency alert'),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _busy ? null : () => _compose(AlertType.locationShare),
              icon: const Icon(Icons.share_location_rounded),
              label: const Text('Share current location'),
            ),
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: AppCard(
                color: surface,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(_status),
                    if (_skip != null) ...[
                      const SizedBox(height: 10),
                      const LinearProgressIndicator(),
                      TextButton(
                        onPressed: () {
                          if (!(_skip?.isCompleted ?? true)) {
                            _skip!.complete(const LocationResult());
                          }
                        },
                        child: const Text('Continue without location'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SectionHeader('Your information'),
            AppCard(
              color: surface,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (name.isNotEmpty) Text('Name: $name'),
                  if (contacts.isLoading && contacts.value == null)
                    const Text('Loading contacts…')
                  else if (contacts.hasError && contacts.value == null)
                    TextButton(
                      onPressed: () =>
                          ref.invalidate(emergencyContactsProvider),
                      child: const Text('Contacts did not load. Try again'),
                    )
                  else if (list.isEmpty)
                    const Text('No emergency contacts yet.')
                  else
                    for (final c in list)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${c.name}: ${c.phone}'
                              '${c.receivesAlerts ? '' : ' (no alerts)'}',
                            ),
                          ),
                          IconButton(
                            tooltip: 'Call ${c.name}',
                            icon: const Icon(Icons.call_rounded),
                            onPressed: () => _call(c.name, c.phone),
                          ),
                          IconButton(
                            tooltip: 'Text ${c.name}',
                            icon: const Icon(Icons.sms_rounded),
                            onPressed: _busy
                                ? null
                                : () => _compose(AlertType.sms, c),
                          ),
                        ],
                      ),
                  const SizedBox(height: 10),
                  Text(
                    fix == null
                        ? 'Location: read only when you send or share.'
                        : 'Location: ${fix.coordinates}\n'
                              '${fix.isLastKnown ? 'Last known' : 'Taken'} '
                              '${formatDateTime(fix.timestamp)}',
                  ),
                ],
              ),
            ),
            const SectionHeader('Message preview'),
            AppCard(
              color: surface,
              child: Text(
                fix == null
                    ? '${buildEmergencyMessage(AlertType.sms, senderName: name)}'
                          '\n\nYour location link is added when you send.'
                    : buildEmergencyMessage(
                        AlertType.sms,
                        senderName: name,
                        fix: fix,
                      ),
              ),
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: () => context.push(AppRoutes.emergencyContacts),
              icon: const Icon(Icons.contacts_rounded),
              label: const Text('Manage emergency contacts'),
            ),
            TextButton.icon(
              onPressed: () => context.push(AppRoutes.emergencyHistory),
              icon: const Icon(Icons.history_rounded),
              label: const Text('Alert history'),
            ),
          ],
        ),
      ),
    );
  }
}
