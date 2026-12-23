import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meditrack/core/constants/health_strings.dart';
import 'package:meditrack/core/router/app_router.dart';
import 'package:meditrack/features/documents/data/file_access.dart';
import 'package:meditrack/features/documents/domain/document.dart';
import 'package:meditrack/features/documents/domain/document_repository.dart';
import 'package:meditrack/features/documents/presentation/providers/document_providers.dart';
import 'package:meditrack/features/documents/presentation/screens/document_details_screen.dart';
import 'package:meditrack/features/documents/presentation/screens/upload_document_screen.dart';
import 'package:meditrack/features/medications/presentation/providers/medication_provider.dart';

import 'fakes.dart';

/// A real 1x1 PNG.
final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

final sample = HealthDocument(
  id: 'd1',
  title: 'Blood test',
  category: DocumentCategory.labReport,
  fileName: 'blood.pdf',
  contentType: 'application/pdf',
  fileSize: 2048,
  uploadedAt: DateTime.utc(2026, 12, 22),
);

class FakeDocuments implements DocumentRepository {
  final uploads = <(PickedDocument, DocumentDetails)>[];
  final deleted = <String>[];

  @override
  Future<DocumentPage> list(DocumentFilter filter) async =>
      DocumentPage(items: [sample], total: 1);

  @override
  Future<DocumentSummary> summary() async => DocumentSummary(
      total: 1, byCategory: const {}, recent: [sample]);

  @override
  Future<HealthDocument> get(String id) async => sample;

  @override
  Future<HealthDocument> upload(PickedDocument f, DocumentDetails d) async {
    uploads.add((f, d));
    return sample;
  }

  @override
  Future<HealthDocument> update(String id, DocumentDetails d) async => sample;

  @override
  Future<void> delete(String id) async => deleted.add(id);

  @override
  Future<Uint8List> download(String id) async => png;
}

class FakeFiles implements FileAccess {
  FakeFiles(this.next);
  PickedDocument? next;

  @override
  Future<PickedDocument?> pickFile() async => next;

  @override
  Future<PickedDocument?> takePhoto() async => next;

  @override
  Future<bool> saveCopy(String fileName, Uint8List bytes) async => true;
}

Widget app(Widget screen, FakeDocuments docs, [FakeFiles? files]) {
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, _) => screen),
    GoRoute(
        path: AppRoutes.healthRecords,
        builder: (_, _) => const Scaffold(body: Text('page:records'))),
  ]);
  return ProviderScope(
    overrides: [
      documentRepositoryProvider.overrideWithValue(docs),
      fileAccessProvider.overrideWithValue(files ?? FakeFiles(null)),
      medicationRepositoryProvider
          .overrideWithValue(FakeMedicationRepository()),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void tall(WidgetTester tester) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(400, 1800);
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('a chosen image is uploaded with its details', (tester) async {
    tall(tester);
    final docs = FakeDocuments();
    final files = FakeFiles(PickedDocument(name: 'rx.png', bytes: png));
    await tester.pumpWidget(app(const UploadDocumentScreen(), docs, files));
    await tester.pumpAndSettle();

    await tester.tap(find.text(HealthStrings.chooseFile));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, ' My scan ');
    await tester.tap(find.text(HealthStrings.upload));
    await tester.pumpAndSettle();

    expect(docs.uploads, hasLength(1));
    expect(docs.uploads.single.$2.title, 'My scan');
    expect(docs.uploads.single.$2.category, DocumentCategory.prescription);
    expect(find.text('page:records'), findsOneWidget);
  });

  testWidgets('wrong types and oversized files are refused', (tester) async {
    tall(tester);
    final docs = FakeDocuments();
    final files = FakeFiles(PickedDocument(name: 'a.exe', bytes: png));
    await tester.pumpWidget(app(const UploadDocumentScreen(), docs, files));
    await tester.pumpAndSettle();

    await tester.tap(find.text(HealthStrings.chooseFile));
    await tester.pumpAndSettle();
    expect(find.text(HealthStrings.onlyPdfAndImages), findsOneWidget);

    files.next = PickedDocument(
        name: 'big.png', bytes: Uint8List(maxDocumentBytes + 1));
    await tester.tap(find.text(HealthStrings.chooseFile));
    await tester.pumpAndSettle();
    expect(find.text(HealthStrings.fileTooLarge), findsOneWidget);
    expect(find.textContaining('big.png'), findsNothing);
  });

  testWidgets('delete asks for confirmation first', (tester) async {
    tall(tester);
    final docs = FakeDocuments();
    await tester.pumpWidget(
        app(const DocumentDetailsScreen(documentId: 'd1'), docs));
    await tester.pumpAndSettle();

    await tester.tap(find.text(HealthStrings.deleteDocument));
    await tester.pumpAndSettle();
    await tester.tap(find.text(HealthStrings.cancel));
    await tester.pumpAndSettle();
    expect(docs.deleted, isEmpty);

    await tester.tap(find.text(HealthStrings.deleteDocument));
    await tester.pumpAndSettle();
    await tester.tap(find.text(HealthStrings.delete));
    await tester.pumpAndSettle();
    expect(docs.deleted, ['d1']);
  });
}
