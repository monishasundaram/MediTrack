import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meditrack/core/network/api_client.dart';
import 'package:meditrack/core/router/app_router.dart';
import 'package:meditrack/features/authentication/domain/auth_session.dart';
import 'package:meditrack/features/authentication/presentation/providers/auth_provider.dart';
import 'package:meditrack/features/emergency/data/device_services.dart';
import 'package:meditrack/features/emergency/data/emergency_repository.dart';
import 'package:meditrack/features/emergency/data/emergency_store.dart';
import 'package:meditrack/features/emergency/domain/emergency.dart';
import 'package:meditrack/features/emergency/presentation/providers/emergency_providers.dart';
import 'package:meditrack/features/emergency/presentation/screens/emergency_contacts_screen.dart';
import 'package:meditrack/features/emergency/presentation/screens/emergency_screen.dart';
import 'package:meditrack/features/emergency/presentation/widgets/sos_entry.dart';
import 'package:meditrack/features/profile/presentation/providers/profile_provider.dart';

import 'fakes.dart';

const _ravi = EmergencyContact(
  id: 'c1',
  name: 'Ravi',
  phone: '+919876543210',
  isPrimary: true,
);

class _Repo implements EmergencyRepository {
  _Repo([this.list = const []]);
  List<EmergencyContact> list;
  bool offline = false;
  final alertsSent = <Map<String, dynamic>>[];

  void _check() {
    if (offline) throw const ApiException(isNetwork: true);
  }

  @override
  Future<List<EmergencyContact>> contacts() async {
    _check();
    return list;
  }

  @override
  Future<void> saveContact(EmergencyContact contact) async {
    _check();
    list = [...list, contact];
  }

  @override
  Future<void> deleteContact(String id) async {
    _check();
    list = list.where((c) => c.id != id).toList();
  }

  @override
  Future<void> createAlert(Map<String, dynamic> alert) async {
    _check();
    alertsSent.add(alert);
  }

  @override
  Future<({List<AlertRecord> items, int total})> alerts({
    int offset = 0,
  }) async => (items: <AlertRecord>[], total: 0);
}

class _Store implements EmergencyStore {
  List<EmergencyContact>? contacts;
  List<Map<String, dynamic>> pending = [];

  @override
  Future<List<EmergencyContact>?> readContacts(String account) async =>
      contacts;
  @override
  Future<void> writeContacts(String a, List<EmergencyContact> c) async =>
      contacts = c;
  @override
  Future<String?> readName(String account) async => 'Asha Rao';
  @override
  Future<void> writeName(String account, String name) async {}
  @override
  Future<List<Map<String, dynamic>>> readPending(String a) async => [
    ...pending,
  ];
  @override
  Future<void> writePending(String a, List<Map<String, dynamic>> items) async =>
      pending = [...items];
  @override
  Future<void> clearAll() async {
    contacts = null;
    pending = [];
  }
}

class _Location implements LocationService {
  _Location(this.answer);
  final Future<LocationResult> answer;
  LocationProblem? settingsOpenedFor;

  @override
  Future<LocationResult> current() => answer;
  @override
  Future<void> openSettings(LocationProblem problem) async =>
      settingsOpenedFor = problem;
}

class _Phone {
  _Phone({this.works = true});
  final bool works;
  final opened = <Uri>[];
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return works;
  }
}

Future<void> _pump(
  WidgetTester tester, {
  required _Repo repo,
  required _Phone phone,
  _Store? store,
  LocationService? location,
  String start = AppRoutes.emergency,
  ThemeData? theme,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(400, 2600);
  addTearDown(tester.view.reset);
  final session = FakeSessionStorage()
    ..stored = const AuthSession(accessToken: 't', accountId: 'u1');
  final router = GoRouter(
    initialLocation: start,
    routes: [
      GoRoute(
        path: '/home',
        builder: (_, _) => const Scaffold(body: SosEntry()),
      ),
      GoRoute(
        path: AppRoutes.emergency,
        builder: (_, _) => const EmergencyScreen(),
      ),
      GoRoute(
        path: AppRoutes.emergencyContacts,
        builder: (_, _) => const EmergencyContactsScreen(),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionStorageProvider.overrideWithValue(session),
        profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
        emergencyRepositoryProvider.overrideWithValue(repo),
        emergencyStoreProvider.overrideWithValue(store ?? _Store()),
        deviceLauncherProvider.overrideWithValue(phone.open),
        locationServiceProvider.overrideWithValue(
          location ??
              _Location(
                Future.value(
                  const LocationResult(problem: LocationProblem.denied),
                ),
              ),
        ),
      ],
      child: MaterialApp.router(theme: theme, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  test('message, links and phone validation', () {
    final fix = LocationFix(
      latitude: 11.2,
      longitude: 77.7,
      timestamp: DateTime(2026, 12, 28, 9),
    );
    final message = buildEmergencyMessage(AlertType.sms, fix: fix);
    expect(message, contains('maps?q=11.200000,77.700000'));
    final uri = smsUri(['+911111111111', '2222222222'], message).toString();
    expect(uri, startsWith('sms:+911111111111,2222222222?body=EMERGENCY%20'));
    expect(telUri('112').toString(), 'tel:112');
    expect(validateContactPhone('+91 98765-43210'), isNull);
    expect(validateContactPhone('12345'), isNotNull);
  });

  testWidgets('SOS entry opens the emergency screen', (tester) async {
    await _pump(tester, repo: _Repo(), phone: _Phone(), start: '/home');
    await _tap(tester, 'SOS Emergency');
    expect(find.text('Call 112'), findsOneWidget);
  });

  testWidgets('calling 112 asks first, then only opens the dialer', (
    tester,
  ) async {
    final phone = _Phone();
    final repo = _Repo();
    await _pump(tester, repo: repo, phone: phone);
    await _tap(tester, 'Call 112');
    expect(phone.opened, isEmpty);
    await _tap(tester, 'Open dialer');
    expect(phone.opened.single.toString(), 'tel:112');
    expect(repo.alertsSent.single['status'], 'call_dialer_opened');
  });

  testWidgets('a dialer that cannot open is reported', (tester) async {
    await _pump(tester, repo: _Repo(), phone: _Phone(works: false));
    await _tap(tester, 'Call 112');
    await _tap(tester, 'Open dialer');
    expect(find.textContaining('Could not open the dialer'), findsOneWidget);
  });

  testWidgets('no contacts: explains and links to contacts', (tester) async {
    await _pump(tester, repo: _Repo(), phone: _Phone());
    await _tap(tester, 'Send emergency alert');
    expect(find.text('No contacts to alert'), findsOneWidget);
    await _tap(tester, 'Manage contacts');
    expect(find.byType(EmergencyContactsScreen), findsOneWidget);
  });

  testWidgets('alert works without location and waits for confirmation', (
    tester,
  ) async {
    final phone = _Phone();
    final repo = _Repo([_ravi]);
    await _pump(tester, repo: repo, phone: phone);
    await _tap(tester, 'Send emergency alert');
    expect(find.text(LocationProblem.denied.message), findsOneWidget);
    expect(phone.opened, isEmpty);
    await _tap(tester, 'Open SMS app');
    expect(phone.opened.single.scheme, 'sms');
    expect(repo.alertsSent.single['latitude'], isNull);
    expect(repo.alertsSent.single['status'], 'sms_composer_opened');
  });

  testWidgets('cancel sends nothing', (tester) async {
    final phone = _Phone();
    final repo = _Repo([_ravi]);
    await _pump(tester, repo: repo, phone: phone);
    await _tap(tester, 'Send emergency alert');
    await _tap(tester, 'Cancel');
    expect(phone.opened, isEmpty);
    expect(repo.alertsSent.single['status'], 'cancelled');
  });

  testWidgets('blocked permission offers settings', (tester) async {
    final location = _Location(
      Future.value(
        const LocationResult(problem: LocationProblem.deniedForever),
      ),
    );
    await _pump(
      tester,
      repo: _Repo([_ravi]),
      phone: _Phone(),
      location: location,
    );
    await _tap(tester, 'Send emergency alert');
    await _tap(tester, 'Open settings');
    expect(location.settingsOpenedFor, LocationProblem.deniedForever);
  });

  testWidgets('slow location can be skipped', (tester) async {
    final never = Completer<LocationResult>();
    await _pump(
      tester,
      repo: _Repo([_ravi]),
      phone: _Phone(),
      location: _Location(never.future),
    );
    await tester.tap(find.text('Send emergency alert'));
    await tester.pump();
    await _tap(tester, 'Continue without location');
    expect(find.text('Open SMS app'), findsOneWidget);
  });

  testWidgets('offline: cached contacts still work, history is kept', (
    tester,
  ) async {
    final phone = _Phone();
    final repo = _Repo()..offline = true;
    final store = _Store()..contacts = [_ravi];
    await _pump(tester, repo: repo, phone: phone, store: store);
    await _tap(tester, 'Send emergency alert');
    await _tap(tester, 'Open SMS app');
    expect(phone.opened, hasLength(1));
    expect(store.pending, hasLength(1));
  });

  testWidgets('contact form validates, then saves', (tester) async {
    final repo = _Repo();
    await _pump(
      tester,
      repo: repo,
      phone: _Phone(),
      start: AppRoutes.emergencyContacts,
    );
    await _tap(tester, 'Add contact');
    await _tap(tester, 'Save contact');
    expect(find.text('Enter the contact\'s name.'), findsOneWidget);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Meena');
    await tester.enterText(fields.at(1), '90000 00001');
    await _tap(tester, 'Save contact');
    expect(repo.list.single.phone, '9000000001');
    expect(find.text('Meena'), findsOneWidget);
  });

  testWidgets('deleting a contact asks first', (tester) async {
    final repo = _Repo([_ravi]);
    await _pump(
      tester,
      repo: repo,
      phone: _Phone(),
      start: AppRoutes.emergencyContacts,
    );
    await tester.tap(find.byTooltip('Options for Ravi'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Delete');
    expect(find.text('Delete contact?'), findsOneWidget);
    expect(repo.list, hasLength(1));
    await _tap(tester, 'Delete');
    expect(repo.list, isEmpty);
  });

  testWidgets('renders in light and dark themes', (tester) async {
    for (final theme in [ThemeData.light(), ThemeData.dark()]) {
      await _pump(tester, repo: _Repo([_ravi]), phone: _Phone(), theme: theme);
      expect(find.text('Call Ravi'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
