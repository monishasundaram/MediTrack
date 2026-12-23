import 'package:flutter_test/flutter_test.dart';
import 'package:meditrack/core/network/protected_api.dart';
import 'package:meditrack/features/medications/data/remote_medication_repository.dart';
import 'package:meditrack/features/medications/domain/medication.dart';

import 'fakes.dart';

Map<String, dynamic> medJson({String name = 'Metformin'}) => {
      'id': 'm1',
      'name': name,
      'dosage': '500 mg',
      'form': 'capsule',
      'instructions': null,
      'start_date': '2026-12-01',
      'end_date': '2027-01-31',
      'stock_quantity': 12,
      'low_stock_threshold': 5,
      'is_active': true,
      'schedules': [
        {'id': 's1', 'time_of_day': '08:00'},
        {'id': 's2', 'time_of_day': '20:00'},
      ],
      'created_at': '2026-12-01T10:00:00Z',
      'updated_at': '2026-12-02T10:00:00Z',
    };

const medication = NewMedication(
  name: 'Metformin',
  dosage: '500 mg',
  form: MedicationForm.capsule,
  times: ['08:00', '20:00'],
  stockQuantity: 12,
  lowStockThreshold: 5,
);

void main() {
  RemoteMedicationRepository build(FakeApiClient api) => RemoteMedicationRepository(
        ProtectedApi(
          api: api,
          readToken: () async => 'tok',
          onUnauthorized: () async {},
          utcOffsetMinutes: () => 0,
        ),
      );

  test('list parses the server response', () async {
    final api = FakeApiClient(onSend: (_) => {
          'items': [medJson(), medJson(name: 'Aspirin')],
          'count': 2,
        });
    final list = await build(api).list();
    expect(list.map((m) => m.name), ['Metformin', 'Aspirin']);
    expect(list.first.times, ['08:00', '20:00']);
    expect(list.first.form, MedicationForm.capsule);
    expect(list.first.endDate, DateTime(2027, 1, 31));
    expect(list.first.instructions, isNull);
    expect(api.calls.single.path, '/api/medications');
    expect(api.calls.single.bearerToken, 'tok');
  });

  test('empty list is a valid result', () async {
    final api = FakeApiClient(onSend: (_) => {'items': [], 'count': 0});
    expect(await build(api).list(), isEmpty);
  });

  test('create POSTs the form data', () async {
    final api = FakeApiClient(onSend: (_) => medJson());
    final saved = await build(api).create(medication);
    final call = api.calls.single;
    expect(call.method, 'POST');
    expect(call.path, '/api/medications');
    expect(call.body, {
      'name': 'Metformin',
      'dosage': '500 mg',
      'form': 'capsule',
      'times': ['08:00', '20:00'],
      'stock_quantity': 12,
      'low_stock_threshold': 5,
    });
    expect(saved.id, 'm1');
  });

  test('update PATCHes the medicine and clears empty optional fields with null',
      () async {
    final api = FakeApiClient(onSend: (_) => medJson(name: 'Metformin XR'));
    final saved = await build(api).update('m1', medication);
    final call = api.calls.single;
    expect(call.method, 'PATCH');
    expect(call.path, '/api/medications/m1');
    expect(call.body!['name'], 'Metformin');
    expect(call.body!.containsKey('instructions'), isTrue);
    expect(call.body!['instructions'], isNull);
    expect(call.body!.containsKey('end_date'), isTrue);
    expect(call.body!['end_date'], isNull);
    expect(saved.name, 'Metformin XR');
  });

  test('update sends instructions and end date when present', () async {
    final api = FakeApiClient(onSend: (_) => medJson());
    await build(api).update(
      'm1',
      NewMedication(
        name: 'A',
        dosage: '1 mg',
        form: MedicationForm.tablet,
        times: const ['09:00'],
        stockQuantity: 1,
        lowStockThreshold: 0,
        instructions: 'After meals',
        endDate: DateTime(2027, 3, 9),
      ),
    );
    expect(api.calls.single.body!['instructions'], 'After meals');
    expect(api.calls.single.body!['end_date'], '2027-03-09');
  });

  test('updateStock sends only the stock quantity', () async {
    final api = FakeApiClient(onSend: (_) => medJson());
    await build(api).updateStock('m1', 40);
    expect(api.calls.single.method, 'PATCH');
    expect(api.calls.single.body, {'stock_quantity': 40});
  });

  test('delete calls DELETE on the medicine', () async {
    final api = FakeApiClient();
    await build(api).delete('m1');
    expect(api.calls.single.method, 'DELETE');
    expect(api.calls.single.path, '/api/medications/m1');
  });

  test('create JSON omits empty optionals', () {
    expect(medication.toJson().containsKey('instructions'), isFalse);
    expect(medication.toJson().containsKey('end_date'), isFalse);
  });
}
