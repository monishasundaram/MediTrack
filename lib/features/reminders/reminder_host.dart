import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../authentication/presentation/providers/auth_provider.dart';
import '../dashboard/presentation/providers/dashboard_provider.dart';
import 'reminder_coordinator.dart';
import 'reminder_plan.dart';
import 'reminder_scheduler.dart';

/// App-wide reminder wiring: sync after sign-in and on resume, clear on logout,
/// and open the right dose when a notification is tapped.
class ReminderHost extends ConsumerStatefulWidget {
  const ReminderHost({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<ReminderHost> createState() => _ReminderHostState();
}

class _ReminderHostState extends ConsumerState<ReminderHost>
    with WidgetsBindingObserver {
  /// A tapped dose waiting for the saved session to be restored (or a login).
  ({String scheduleId, String date})? _tapped;
  String? _tappedRefill; // medicine id of a tapped refill alert
  String? _tappedVisit; // appointment id of a tapped visit reminder

  bool get _signedIn {
    final auth = ref.read(authControllerProvider);
    return auth.status == AuthStatus.authenticated && !auth.profileSetupPending;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref
        .read(reminderSchedulerProvider)
        .start(_onTap)
        .catchError((Object _) {});
    ref.listenManual<AuthState>(
      authControllerProvider,
      _onAuth,
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onTap(String? payload) {
    _tapped = decodePayload(payload) ?? _tapped;
    _tappedRefill = decodeRefillPayload(payload) ?? _tappedRefill;
    _tappedVisit = decodeAppointmentPayload(payload) ?? _tappedVisit;
    _openTapped();
  }

  void _onAuth(AuthState? previous, AuthState next) {
    final coordinator = ref.read(reminderCoordinatorProvider);
    if (next.status == AuthStatus.authenticated) {
      if (previous?.status != AuthStatus.authenticated) coordinator.sync();
      _openTapped();
    } else if (previous?.status == AuthStatus.authenticated &&
        !next.sessionExpired) {
      // A real logout. An expired session keeps the user's own reminders.
      _tapped = null;
      _tappedRefill = null;
      _tappedVisit = null;
      coordinator.cancelAll();
    }
  }

  void _openTapped() {
    if (_tapped == null && _tappedRefill == null && _tappedVisit == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_signedIn) return;
      final dose = _tapped;
      final refill = _tappedRefill;
      _tapped = null;
      _tappedRefill = null;
      final visit = _tappedVisit;
      _tappedVisit = null;
      final router = ref.read(routerProvider);
      if (dose != null) {
        router.push(AppRoutes.doseDetailsPath(dose.scheduleId, dose.date));
      }
      if (refill != null) router.push(AppRoutes.stockDetailsPath(refill));
      if (visit != null) router.push(AppRoutes.appointmentDetailsPath(visit));
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    ref.invalidate(reminderPermissionProvider);
    // Picks up a new day, a new time zone and changes from other devices.
    if (_signedIn) refreshHealthData(ref);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
