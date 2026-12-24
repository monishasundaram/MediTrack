import 'package:meditrack/core/network/api_client.dart';
import 'package:meditrack/features/appointments/domain/appointment.dart';
import 'package:meditrack/features/appointments/domain/appointment_repository.dart';
import 'package:meditrack/features/authentication/data/session_storage.dart';
import 'package:meditrack/features/authentication/domain/auth_exception.dart';
import 'package:meditrack/features/authentication/domain/auth_repository.dart';
import 'package:meditrack/features/authentication/domain/auth_session.dart';
import 'package:meditrack/features/dashboard/domain/dashboard_repository.dart';
import 'package:meditrack/features/dashboard/domain/dashboard_summary.dart';
import 'package:meditrack/features/medications/domain/medication.dart';
import 'package:meditrack/features/medications/domain/medication_repository.dart';
import 'package:meditrack/features/notifications/domain/app_notification.dart';
import 'package:meditrack/features/notifications/domain/notification_repository.dart';
import 'package:meditrack/features/profile/domain/profile_repository.dart';
import 'package:meditrack/features/profile/domain/user_profile.dart';

// ---------------- auth ----------------
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.restored});
  AuthSession? restored;
  AuthException? loginError;
  int loginCalls = 0;
  int logoutCalls = 0;
  Future<void> Function()? loginGate;

  @override
  Future<AuthSession?> restoreSession() async => restored;

  @override
  Future<AuthSession> login(
      {required String email, required String password}) async {
    loginCalls++;
    await loginGate?.call();
    if (loginError != null) throw loginError!;
    return const AuthSession(accessToken: 'token');
  }

  @override
  Future<void> logout() async => logoutCalls++;

  @override
  Future<AuthSession> register(
          {required String fullName,
          required String email,
          required String phone,
          required String password}) async =>
      const AuthSession(accessToken: 'token');

  @override
  Future<void> requestPasswordReset(String email) async {}

  @override
  Future<void> resetPassword(
      {required String token, required String newPassword}) async {}
}

class FakeSessionStorage extends SessionStorage {
  AuthSession? stored;
  bool cleared = false;

  @override
  Future<AuthSession?> read() async => stored;

  @override
  Future<void> save(AuthSession s) async => stored = s;

  @override
  Future<void> clear() async {
    stored = null;
    cleared = true;
  }
}

class RecordedCall {
  RecordedCall(this.method, this.path, this.query, this.body, this.bearerToken);
  final String method;
  final String path;
  final Map<String, dynamic>? query;
  final Map<String, dynamic>? body;
  final String? bearerToken;
}

class FakeApiClient extends ApiClient {
  FakeApiClient({bool configured = true, this.onSend, this.onGet})
      : super(baseUrl: configured ? 'http://test' : '');

  final Map<String, dynamic> Function(RecordedCall call)? onSend;
  final Map<String, dynamic> Function(String path, String? token)? onGet;
  final List<RecordedCall> calls = [];

  @override
  Future<Map<String, dynamic>> send(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
    String? bearerToken,
  }) async {
    final call = RecordedCall(method, path, query, body, bearerToken);
    calls.add(call);
    return onSend?.call(call) ?? <String, dynamic>{};
  }

  @override
  Future<Map<String, dynamic>> getJson(String path, {String? bearerToken}) async =>
      onGet?.call(path, bearerToken) ?? <String, dynamic>{};
}

// ---------------- sample data ----------------
DoseItem sampleDose(String id, String name, String time, DoseStatus status) =>
    DoseItem(
      scheduleId: id,
      medicationId: 'm-$id',
      medicationName: name,
      dosage: '500 mg',
      form: MedicationForm.tablet,
      time: time,
      status: status,
    );

DashboardSummary sampleSummary({int unread = 2}) => DashboardSummary(
      userName: 'Asha Rao',
      date: DateTime(2026, 12, 17),
      adherence: const Adherence(
          total: 3, taken: 1, skipped: 0, missed: 0, pending: 2, percent: 33),
      nextDose: sampleDose('s2', 'Metformin', '13:00', DoseStatus.pending),
      today: [
        sampleDose('s1', 'Aspirin', '08:00', DoseStatus.taken),
        sampleDose('s2', 'Metformin', '13:00', DoseStatus.pending),
        sampleDose('s3', 'Vitamin D', '20:00', DoseStatus.pending),
      ],
      lowStock: const [
        LowStockItem(
          medicationId: 'm3',
          name: 'Vitamin D',
          dosage: '1000 IU',
          stockQuantity: 3,
          lowStockThreshold: 5,
        ),
      ],
      appointments: [
        Appointment(
          id: 'a1',
          title: 'Cardiology check-up',
          startsAt: DateTime(2026, 12, 20, 10, 30),
          doctorName: 'Dr. Mehta',
        ),
      ],
      unreadNotifications: unread,
    );

DashboardSummary emptySummary() => DashboardSummary(
      userName: 'Asha Rao',
      date: DateTime(2026, 12, 17),
      adherence: const Adherence(
          total: 0, taken: 0, skipped: 0, missed: 0, pending: 0, percent: 0),
      nextDose: null,
      today: const [],
      lowStock: const [],
      appointments: const [],
      unreadNotifications: 0,
    );

// ---------------- feature fakes ----------------
class FakeDashboardRepository implements DashboardRepository {
  FakeDashboardRepository(this.onSummary);
  final Future<DashboardSummary> Function(int call) onSummary;
  int calls = 0;

  @override
  Future<DashboardSummary> summary() => onSummary(++calls);
}

Medication sampleMedication({
  String id = 'm1',
  String name = 'Metformin',
  List<String> times = const ['08:00', '20:00'],
  num stock = 30,
  String? instructions = 'With food',
  DateTime? endDate,
}) =>
    Medication(
      id: id,
      name: name,
      dosage: '500 mg',
      form: MedicationForm.tablet,
      times: times,
      stockQuantity: stock,
      lowStockThreshold: 5,
      startDate: DateTime(2026, 12, 1),
      instructions: instructions,
      endDate: endDate,
    );

class FakeMedicationRepository implements MedicationRepository {
  FakeMedicationRepository({List<Medication>? meds}) : meds = meds ?? [];

  final List<Medication> meds;
  final List<(String, DoseStatus)> doseUpdates = [];
  final List<NewMedication> created = [];
  final List<(String, NewMedication)> updated = [];
  final List<(String, num)> stockUpdates = [];
  final List<String> deleted = [];

  /// Make the next N list() calls fail (to test error + retry).
  int failListTimes = 0;
  Object? writeError;
  int listCalls = 0;

  void _maybeFailWrite() {
    if (writeError != null) throw writeError!;
  }

  @override
  Future<List<Medication>> list() async {
    listCalls++;
    if (failListTimes > 0) {
      failListTimes--;
      throw const ApiException(isNetwork: true);
    }
    return List.of(meds);
  }

  @override
  Future<Medication> get(String id) async =>
      meds.firstWhere((m) => m.id == id);

  @override
  Future<Medication> create(NewMedication m) async {
    _maybeFailWrite();
    created.add(m);
    final saved = sampleMedication(
        id: 'new-${created.length}', name: m.name, times: m.times);
    meds.add(saved);
    return saved;
  }

  @override
  Future<Medication> update(String id, NewMedication m) async {
    _maybeFailWrite();
    updated.add((id, m));
    return sampleMedication(id: id, name: m.name, times: m.times);
  }

  @override
  Future<Medication> updateStock(String id, num stockQuantity) async {
    _maybeFailWrite();
    stockUpdates.add((id, stockQuantity));
    return sampleMedication(id: id, stock: stockQuantity);
  }

  @override
  Future<void> delete(String id) async {
    _maybeFailWrite();
    deleted.add(id);
    meds.removeWhere((m) => m.id == id);
  }

  @override
  Future<DoseItem> setDoseStatus(String scheduleId, DoseStatus status) async {
    doseUpdates.add((scheduleId, status));
    return sampleDose(scheduleId, 'Metformin', '13:00', status);
  }
}

class FakeAppointmentRepository implements AppointmentRepository {
  FakeAppointmentRepository([List<Appointment>? items]) : items = items ?? [];

  List<Appointment> items;
  final List<NewAppointment> created = [];
  final List<(String, NewAppointment)> updated = [];
  final List<(String, AppointmentStatus)> statuses = [];
  final List<String> deleted = [];
  final List<(AppointmentFilter, int)> searches = [];

  /// Total reported by search, to test "Load more".
  int? total;
  Object? readError;
  Object? writeError;
  Future<void> Function()? writeGate;

  Future<void> _write() async {
    await writeGate?.call();
    if (writeError != null) throw writeError!;
  }

  @override
  Future<List<Appointment>> upcoming() async {
    if (readError != null) throw readError!;
    return items;
  }

  @override
  Future<AppointmentPage> search(AppointmentFilter filter,
      {int offset = 0, int limit = 20}) async {
    searches.add((filter, offset));
    if (readError != null) throw readError!;
    return AppointmentPage(
        items: offset == 0 ? items : const [], total: total ?? items.length);
  }

  @override
  Future<List<String>> specialities() async => const ['Cardiology'];

  @override
  Future<Appointment> get(String id) async {
    if (readError != null) throw readError!;
    return items.firstWhere((a) => a.id == id);
  }

  @override
  Future<Appointment> create(NewAppointment appointment) async {
    await _write();
    created.add(appointment);
    return Appointment(
        id: 'new', title: appointment.title, startsAt: appointment.startsAt);
  }

  @override
  Future<Appointment> update(String id, NewAppointment appointment) async {
    await _write();
    updated.add((id, appointment));
    return items.firstWhere((a) => a.id == id);
  }

  @override
  Future<Appointment> setStatus(String id, AppointmentStatus status) async {
    await _write();
    statuses.add((id, status));
    return items.firstWhere((a) => a.id == id);
  }

  @override
  Future<void> delete(String id) async {
    await _write();
    deleted.add(id);
  }
}

class FakeNotificationRepository implements NotificationRepository {
  @override
  Future<NotificationFeed> list() async =>
      const NotificationFeed(items: [], unreadCount: 0);
  @override
  Future<void> markRead(String id) async {}
  @override
  Future<void> markAllRead() async {}
}

class FakeProfileRepository implements ProfileRepository {
  @override
  Future<UserProfile> me() async => UserProfile(
        id: 'u1',
        fullName: 'Asha Rao',
        email: 'asha@example.com',
        phone: '+919876543210',
        createdAt: DateTime(2026, 12, 1),
      );
}
