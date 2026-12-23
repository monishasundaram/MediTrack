import 'dart:typed_data';

import 'document.dart';

abstract interface class DocumentRepository {
  Future<DocumentPage> list(DocumentFilter filter);
  Future<DocumentSummary> summary();
  Future<HealthDocument> get(String id);
  Future<HealthDocument> upload(PickedDocument file, DocumentDetails details);
  Future<HealthDocument> update(String id, DocumentDetails details);
  Future<void> delete(String id);
  Future<Uint8List> download(String id);
}
