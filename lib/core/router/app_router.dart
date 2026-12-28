import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/appointments/presentation/screens/appointment_browser_screen.dart';
import '../../features/appointments/presentation/screens/appointment_details_screen.dart';
import '../../features/appointments/presentation/screens/appointment_form_screen.dart';
import '../../features/appointments/presentation/screens/appointments_screen.dart';
import '../../features/authentication/presentation/providers/auth_provider.dart';
import '../../features/authentication/presentation/screens/forgot_password_screen.dart';
import '../../features/authentication/presentation/screens/login_screen.dart';
import '../../features/authentication/presentation/screens/register_screen.dart';
import '../../features/authentication/presentation/screens/reset_password_screen.dart';
import '../../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../../features/dashboard/presentation/screens/home_shell.dart';
import '../../features/doses/presentation/screens/adherence_screen.dart';
import '../../features/doses/presentation/screens/dose_details_screen.dart';
import '../../features/doses/presentation/screens/history_screen.dart';
import '../../features/doses/presentation/screens/schedule_screen.dart';
import '../../features/emergency/presentation/screens/emergency_contacts_screen.dart';
import '../../features/emergency/presentation/screens/emergency_history_screen.dart';
import '../../features/emergency/presentation/screens/emergency_screen.dart';
import '../../features/documents/domain/document.dart';
import '../../features/documents/presentation/screens/document_details_screen.dart';
import '../../features/documents/presentation/screens/document_list_screen.dart';
import '../../features/documents/presentation/screens/document_preview_screen.dart';
import '../../features/documents/presentation/screens/edit_document_screen.dart';
import '../../features/documents/presentation/screens/health_records_screen.dart';
import '../../features/documents/presentation/screens/upload_document_screen.dart';
import '../../features/medications/presentation/screens/add_medicine_screen.dart';
import '../../features/medications/presentation/screens/edit_medicine_screen.dart';
import '../../features/medications/presentation/screens/medicine_details_screen.dart';
import '../../features/medications/presentation/screens/medicines_screen.dart';
import '../../features/medicine_intelligence/presentation/medicine_intelligence_screen.dart';
import '../../features/notifications/presentation/screens/notifications_screen.dart';
import '../../features/profile/presentation/screens/profile_screen.dart';
import '../../features/sync/presentation/offline_sync_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../../features/family/presentation/screens/family_screen.dart';
import '../../features/stock/presentation/screens/refill_form_screen.dart';
import '../../features/stock/presentation/screens/refill_history_screen.dart';
import '../../features/stock/presentation/screens/stock_details_screen.dart';
import '../../features/stock/presentation/screens/stock_overview_screen.dart';
import '../../features/stock/presentation/screens/update_stock_screen.dart';
import '../../features/welcome/presentation/screens/welcome_screen.dart';
import '../widgets/coming_soon_screen.dart';
import '../widgets/meditrack_logo.dart';

abstract final class AppRoutes {
  static const splash = '/';
  static const welcome = '/welcome';
  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';
  static const resetPassword = '/reset-password';
  static const profileSetup = '/profile-setup';

  // Bottom-navigation tabs
  static const dashboard = '/dashboard';
  static const medicines = '/medicines';
  static const appointments = '/appointments';
  static const profile = '/profile';
  static const family = '/family';
  static const settings = '/settings';
  static const emergency = '/emergency';
  static const emergencyContacts = '/emergency/contacts';
  static const emergencyHistory = '/emergency/history';

  // Full-screen pages opened on top of the tabs
  static const addMedicine = '/medicines/add';
  static const medicineDetails = '/medicines/:id';
  static const editMedicine = '/medicines/:id/edit';
  static const addAppointment = '/appointments/add';
  static const appointmentDetails = '/appointments/:id';
  static const allAppointments = '/appointments/all';
  static const appointmentHistory = '/appointments/history';
  static const editAppointment = '/appointments/:id/edit';
  static String editAppointmentPath(String id) => '/appointments/$id/edit';
  static const notifications = '/notifications';
  static const medicineSearch = '/medicine-search';
  static const schedule = '/schedule';
  static const history = '/history';
  static const adherence = '/adherence';
  static const doseDetails = '/doses/:scheduleId';

  static const stock = '/stock';
  static const stockDetails = '/stock/:id';
  static const updateStock = '/stock/:id/update';
  static const refillForm = '/stock/:id/refill';
  static const stockHistory = '/stock/:id/history';

  static String stockDetailsPath(String id) => '/stock/$id';
  static String updateStockPath(String id) => '/stock/$id/update';
  static String stockHistoryPath(String id) => '/stock/$id/history';
  static String refillFormPath(String id, {String? refillId}) =>
      '/stock/$id/refill${refillId == null ? '' : '?refill=$refillId'}';

  static const healthRecords = '/records';
  static const documentList = '/records/documents';
  static const uploadDocument = '/records/upload';
  static const documentDetails = '/records/documents/:id';
  static const documentPreview = '/records/documents/:id/preview';
  static const editDocument = '/records/documents/:id/edit';

  static String documentListPath(String category) =>
      '/records/documents?category=$category';
  static String documentPath(String id) => '/records/documents/$id';
  static String documentPreviewPath(String id) =>
      '/records/documents/$id/preview';
  static String editDocumentPath(String id) => '/records/documents/$id/edit';

  static String doseDetailsPath(String scheduleId, String date) =>
      '/doses/$scheduleId?date=$date';

  static String medicineDetailsPath(String id) => '/medicines/$id';
  static String editMedicinePath(String id) => '/medicines/$id/edit';
  static String appointmentDetailsPath(String id) => '/appointments/$id';

  static const publicRoutes = {
    welcome,
    login,
    register,
    forgotPassword,
    resetPassword,
  };
}

final routerProvider = Provider<GoRouter>((ref) {
  // Bridges Riverpod auth changes into go_router redirects.
  final refresh = ValueNotifier<AuthState>(const AuthState());
  ref.listen<AuthState>(authControllerProvider, (_, next) {
    refresh.value = next;
  });
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final loc = state.matchedLocation;

      if (auth.status == AuthStatus.unknown) {
        return loc == AppRoutes.splash ? null : AppRoutes.splash;
      }
      final isPublic = AppRoutes.publicRoutes.contains(loc);

      if (auth.status == AuthStatus.authenticated) {
        if (auth.profileSetupPending) {
          return loc == AppRoutes.profileSetup ? null : AppRoutes.profileSetup;
        }
        return (isPublic ||
                loc == AppRoutes.splash ||
                loc == AppRoutes.profileSetup)
            ? AppRoutes.dashboard
            : null;
      }
      // Not signed in: every non-public route is protected.
      if (loc == AppRoutes.splash) return AppRoutes.welcome;
      if (!isPublic) {
        return auth.sessionExpired ? AppRoutes.login : AppRoutes.welcome;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (_, _) =>
            const Scaffold(body: Center(child: MediTrackLogo(size: 96))),
      ),
      GoRoute(
        path: AppRoutes.welcome,
        builder: (_, _) => const WelcomeScreen(),
      ),
      GoRoute(path: AppRoutes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(
        path: AppRoutes.register,
        builder: (_, _) => const RegisterScreen(),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        builder: (_, state) =>
            ResetPasswordScreen(token: state.uri.queryParameters['token']),
      ),
      GoRoute(
        path: '/offline-sync',
        builder: (_, _) => const OfflineSyncScreen(),
      ),
      GoRoute(
        path: AppRoutes.profileSetup,
        // PLACEHOLDER until the Profile Setup screen is built.
        builder: (_, _) => ComingSoonScreen(
          title: 'Profile Setup',
          actionLabel: 'Continue to Dashboard',
          onAction: () =>
              ref.read(authControllerProvider.notifier).completeProfileSetup(),
        ),
      ),

      // ---- Signed-in area: 4 tabs sharing one bottom navigation bar ----
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => HomeShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.dashboard,
                builder: (_, _) => const DashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.medicines,
                builder: (_, _) => const MedicinesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.appointments,
                builder: (_, _) => const AppointmentsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.family,
                builder: (_, _) => const FamilyScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (_, _) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),

      GoRoute(
        path: AppRoutes.emergency,
        builder: (_, _) => const EmergencyScreen(),
      ),
      GoRoute(
        path: AppRoutes.emergencyContacts,
        builder: (_, _) => const EmergencyContactsScreen(),
      ),
      GoRoute(
        path: AppRoutes.emergencyHistory,
        builder: (_, _) => const EmergencyHistoryScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (_, _) => const SettingsScreen(),
      ),

      // ---- Full-screen pages (static paths before ':id' paths) ----
      GoRoute(
        path: AppRoutes.addMedicine,
        builder: (_, _) => const AddMedicineScreen(),
      ),
      GoRoute(
        path: AppRoutes.medicineDetails,
        builder: (_, state) =>
            MedicineDetailsScreen(medicineId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.editMedicine,
        builder: (_, state) =>
            EditMedicineScreen(medicineId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.addAppointment,
        builder: (_, _) => const AddAppointmentScreen(),
      ),
      GoRoute(
        path: AppRoutes.allAppointments,
        builder: (_, _) => const AppointmentBrowserScreen(),
      ),
      GoRoute(
        path: AppRoutes.appointmentHistory,
        builder: (_, _) => const AppointmentBrowserScreen(history: true),
      ),
      GoRoute(
        path: AppRoutes.editAppointment,
        builder: (_, state) =>
            EditAppointmentScreen(appointmentId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.appointmentDetails,
        builder: (_, state) => AppointmentDetailsScreen(
          appointmentId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: AppRoutes.schedule,
        builder: (_, _) => const ScheduleScreen(),
      ),
      GoRoute(
        path: AppRoutes.history,
        builder: (_, _) => const HistoryScreen(),
      ),
      GoRoute(
        path: AppRoutes.adherence,
        builder: (_, _) => const AdherenceScreen(),
      ),
      GoRoute(
        path: AppRoutes.doseDetails,
        builder: (_, state) => DoseDetailsScreen(
          scheduleId: state.pathParameters['scheduleId']!,
          date: state.uri.queryParameters['date'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.stock,
        builder: (_, _) => const StockOverviewScreen(),
      ),
      GoRoute(
        path: AppRoutes.stockDetails,
        builder: (_, state) =>
            StockDetailsScreen(medicineId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.updateStock,
        builder: (_, state) =>
            UpdateStockScreen(medicineId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.refillForm,
        builder: (_, state) => RefillFormScreen(
          medicineId: state.pathParameters['id']!,
          refillId: state.uri.queryParameters['refill'],
        ),
      ),
      GoRoute(
        path: AppRoutes.stockHistory,
        builder: (_, state) =>
            RefillHistoryScreen(medicineId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.healthRecords,
        builder: (_, _) => const HealthRecordsScreen(),
      ),
      GoRoute(
        path: AppRoutes.documentList,
        builder: (_, state) {
          final wanted = state.uri.queryParameters['category'];
          return DocumentListScreen(
            initialCategory: wanted == null
                ? null
                : DocumentCategory.parse(wanted),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.uploadDocument,
        builder: (_, _) => const UploadDocumentScreen(),
      ),
      GoRoute(
        path: AppRoutes.documentDetails,
        builder: (_, state) =>
            DocumentDetailsScreen(documentId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.documentPreview,
        builder: (_, state) =>
            DocumentPreviewScreen(documentId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.editDocument,
        builder: (_, state) =>
            EditDocumentScreen(documentId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.notifications,
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(
        path: AppRoutes.medicineSearch,
        // PLACEHOLDER: the AI medicine search module is built separately.
        builder: (_, state) => MedicineIntelligenceScreen(
          documentId: state.uri.queryParameters['documentId'],
        ),
      ),
    ],
  );
});
