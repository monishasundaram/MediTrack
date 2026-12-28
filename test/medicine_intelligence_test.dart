import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meditrack/core/constants/app_strings.dart';
import 'package:meditrack/core/network/api_client.dart';
import 'package:meditrack/core/utils/source_launcher.dart';
import 'package:meditrack/features/medicine_intelligence/data/medicine_intelligence_repository.dart';
import 'package:meditrack/features/medicine_intelligence/presentation/medicine_intelligence_screen.dart';

class _FakeRepo implements MedicineIntelligenceRepository {
  final calls = <String>[];
  String url = 'https://example.org/label';
  Object? error;
  Completer<void>? gate;

  Future<Map<String, dynamic>> _reply(
    String call,
    Map<String, dynamic> data,
  ) async {
    calls.add(call);
    await gate?.future;
    if (error != null) throw error!;
    return data;
  }

  @override
  Future<Map<String, dynamic>> search(String query) => _reply('search:$query', {
    'concepts': [
      {'name': 'Paracetamol', 'source_name': 'RxNorm', 'source_url': url},
    ],
  });

  @override
  Future<Map<String, dynamic>> safety(String query) =>
      _reply('safety:$query', {});

  @override
  Future<Map<String, dynamic>> explain(
    String query, {
    required bool consent,
  }) => _reply('explain:$query:$consent', {'summary': 'Plain summary'});

  @override
  Future<Map<String, dynamic>> extractPrescription(String documentId) =>
      _reply('ocr:$documentId', {'status': 'done', 'extracted_text': 'Rx'});

  @override
  Future<Map<String, dynamic>> searchReviewedPrescription(
    String documentId,
    String medicineName,
  ) => _reply('reviewed:$documentId:$medicineName', {});
}

Future<void> _pump(
  WidgetTester tester,
  _FakeRepo repo, {
  String? documentId,
  SourceLauncher? launcher,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(400, 3000);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        medicineIntelligenceRepositoryProvider.overrideWithValue(repo),
        sourceLauncherProvider.overrideWithValue(
          launcher ?? (_) async => true,
        ),
      ],
      child: MaterialApp(
        home: MedicineIntelligenceScreen(documentId: documentId),
      ),
    ),
  );
}

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> _openLink(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField), 'paracetamol');
  await _tapText(tester, 'Search references');
  await _tapText(tester, 'View source link');
}

void main() {
  testWidgets('the three tabs share the name and call their own API', (
    tester,
  ) async {
    final repo = _FakeRepo();
    await _pump(tester, repo);
    await tester.enterText(find.byType(TextField), 'paracetamol');
    await _tapText(tester, 'Search references');
    expect(find.text('Paracetamol'), findsOneWidget);

    await _tapText(tester, 'Safety');
    await _tapText(tester, 'View safety information');
    expect(find.textContaining('No section was returned'), findsNWidgets(4));
    expect(repo.calls, ['search:paracetamol', 'safety:paracetamol']);
  });

  testWidgets('nothing is sent to AI without consent', (tester) async {
    final repo = _FakeRepo();
    await _pump(tester, repo);
    await _tapText(tester, 'AI explain');
    await tester.enterText(find.byType(TextField), 'paracetamol');

    await _tapText(tester, 'Explain with AI');
    expect(find.text('Send public reference data to AI?'), findsOneWidget);
    await _tapText(tester, 'Cancel');
    expect(repo.calls, isEmpty);

    await _tapText(tester, 'Explain with AI');
    await _tapText(tester, 'I agree, continue');
    expect(repo.calls, ['explain:paracetamol:true']);
    expect(find.text('Plain summary'), findsOneWidget);
  });

  testWidgets('a running request cannot be sent twice', (tester) async {
    final repo = _FakeRepo()..gate = Completer<void>();
    await _pump(tester, repo);
    await tester.enterText(find.byType(TextField), 'paracetamol');
    await tester.tap(find.text('Search references'));
    await tester.pump();
    await tester.tap(find.text('Search references'));
    await tester.pump();
    expect(repo.calls.length, 1);
    repo.gate!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('a failed search shows an error that can be retried', (
    tester,
  ) async {
    final repo = _FakeRepo()..error = const ApiException(isNetwork: true);
    await _pump(tester, repo);
    await tester.enterText(find.byType(TextField), 'paracetamol');
    await _tapText(tester, 'Search references');
    expect(find.text(AppStrings.errNetwork), findsOneWidget);

    repo.error = null;
    await _tapText(tester, 'Try again');
    expect(find.text('Paracetamol'), findsOneWidget);
    expect(repo.calls.length, 2);
  });

  testWidgets('prescription text is reviewed before searching', (tester) async {
    final repo = _FakeRepo();
    await _pump(tester, repo, documentId: 'd1');
    await _tapText(tester, 'Extract prescription text');
    await tester.enterText(
      find.widgetWithText(TextField, 'Medicine name you have verified'),
      'paracetamol',
    );
    await _tapText(tester, 'Search this reviewed name');
    expect(repo.calls, ['ocr:d1', 'reviewed:d1:paracetamol']);
  });

  testWidgets('an https source opens in the browser', (tester) async {
    final opened = <Uri>[];
    await _pump(
      tester,
      _FakeRepo(),
      launcher: (uri) async {
        opened.add(uri);
        return true;
      },
    );
    await _openLink(tester);
    await _tapText(tester, 'Open in browser');
    expect(opened, [Uri.parse('https://example.org/label')]);
  });

  testWidgets('a launch failure is explained', (tester) async {
    await _pump(
      tester,
      _FakeRepo(),
      launcher: (_) async => throw PlatformException(code: 'x'),
    );
    await _openLink(tester);
    await _tapText(tester, 'Open in browser');
    expect(find.textContaining('Could not open the link'), findsOneWidget);
  });

  testWidgets('a non-https link can only be copied', (tester) async {
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await _pump(tester, _FakeRepo()..url = 'http://example.org');
    await _openLink(tester);
    expect(find.text('Open in browser'), findsNothing);
    await _tapText(tester, 'Copy link');
    expect(copied, 'http://example.org');
  });

  test('only https links with a host are accepted', () {
    expect(secureSourceUri('https://example.org/a'), isNotNull);
    for (final bad in ['', 'http://a.org', 'javascript:alert(1)', 'https://']) {
      expect(secureSourceUri(bad), isNull, reason: bad);
    }
  });
}
