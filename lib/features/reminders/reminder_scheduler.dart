import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import 'reminder_plan.dart';

enum ReminderPermission {
  unsupported,
  denied,

  /// Notifications are allowed but exact alarms are not: may arrive late.
  inexact,
  granted,
}

abstract interface class ReminderScheduler {
  /// Sets up the plugin and reports taps, including the tap that started the app.
  Future<void> start(void Function(String? payload) onTap);

  /// Makes the pending alarms equal [reminders], except that alarms of a kind
  /// in [keep] are never removed.
  Future<void> replaceAll(
    List<Reminder> reminders, {
    Set<ReminderKind> keep = const {},
  });
  Future<void> cancel(int id);
  Future<void> cancelAll();
  Future<ReminderPermission> permission();
  Future<void> requestPermission();
}

class LocalReminderScheduler implements ReminderScheduler {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;
  void Function(String? payload)? _onTap;

  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// Initialises once; a failed attempt can be retried.
  Future<void> _init() async {
    try {
      await (_ready ??= _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_notification'),
        ),
        onDidReceiveNotificationResponse: (r) => _onTap?.call(r.payload),
      ));
    } catch (_) {
      _ready = null;
      rethrow;
    }
  }

  @override
  Future<void> start(void Function(String? payload) onTap) async {
    if (!_supported) return;
    _onTap = onTap;
    await _init();
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      onTap(launch!.notificationResponse?.payload);
    }
  }

  @override
  Future<void> replaceAll(
    List<Reminder> reminders, {
    Set<ReminderKind> keep = const {},
  }) async {
    if (!_supported) return;
    await _init();
    final wanted = {for (final r in reminders) r.id};
    final pending = await _plugin.pendingNotificationRequests();
    for (final id in staleReminderIds(
      [for (final p in pending) (p.id, p.payload)],
      wanted,
      keep,
    )) {
      await _plugin.cancel(id: id);
    }
    final exact = await _android?.canScheduleExactNotifications() ?? false;
    // Re-scheduling an existing id replaces it, so this cannot duplicate, and
    // it restores alarms the system may have dropped (e.g. after force stop).
    for (final r in reminders) {
      // The time may have passed while we were working.
      if (!r.at.isAfter(DateTime.now())) continue;
      // A separate Android channel, so visit reminders can be muted on their own.
      final visit = reminderKindOf(r.payload) == ReminderKind.appointment;
      await _plugin.zonedSchedule(
        id: r.id,
        title: r.title,
        body: r.body,
        payload: r.payload,
        // An absolute instant: local time (incl. DST) was already applied.
        scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            visit ? 'appointment_reminders' : 'dose_reminders',
            visit ? 'Appointment reminders' : 'Medicine reminders',
            channelDescription: 'Reminders at the times you saved',
            importance: Importance.max,
            priority: Priority.high,
          ),
        ),
      );
    }
  }

  @override
  Future<void> cancel(int id) async {
    if (!_supported) return;
    await _init();
    await _plugin.cancel(id: id);
  }

  @override
  Future<void> cancelAll() async {
    if (!_supported) return;
    await _init();
    await _plugin.cancelAll();
  }

  @override
  Future<ReminderPermission> permission() async {
    if (!_supported) return ReminderPermission.unsupported;
    await _init();
    final android = _android;
    if (android == null) return ReminderPermission.unsupported;
    if (!(await android.areNotificationsEnabled() ?? false)) {
      return ReminderPermission.denied;
    }
    return (await android.canScheduleExactNotifications() ?? false)
        ? ReminderPermission.granted
        : ReminderPermission.inexact;
  }

  @override
  Future<void> requestPermission() async {
    if (!_supported) return;
    await _init();
    final android = _android;
    if (android == null) return;
    if (!(await android.areNotificationsEnabled() ?? false)) {
      await android.requestNotificationsPermission();
    } else if (!(await android.canScheduleExactNotifications() ?? false)) {
      await android.requestExactAlarmsPermission();
    }
  }
}

final reminderSchedulerProvider = Provider<ReminderScheduler>(
  (_) => LocalReminderScheduler(),
);
