import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/protected_api.dart';
import '../../../core/utils/date_format.dart';
import '../domain/document.dart';
import '../domain/document_repository.dart';

class RemoteDocumentRepository implements DocumentRepository {
  RemoteDocumentRepository(this._api);
  final ProtectedApi _api;

  static const _base = '/api/documents';

  static Map<String, dynamic> _map(Object? e) =>
      Map<String, dynamic>.from(e as Map);

  static List<HealthDocument> _documents(Object? list) => [
    for (final e in list as List) HealthDocument.fromJson(_map(e)),
  ];

  @override
  Future<DocumentPage> list(DocumentFilter f) async {
    final json = await _api.get(
      _base,
      query: {
        'limit': 100,
        if (f.category != null) 'category': f.category!.wire,
        if (f.query.trim().isNotEmpty) 'q': f.query.trim(),
        if (f.from != null) 'date_from': isoDate(f.from!),
        if (f.to != null) 'date_to': isoDate(f.to!),
      },
    );
    return DocumentPage(
      items: _documents(json['items']),
      total: json['count'] as int,
    );
  }

  @override
  Future<DocumentSummary> summary() async {
    final json = await _api.get('$_base/summary');
    final counts = _map(json['by_category']);
    return DocumentSummary(
      total: json['total'] as int,
      byCategory: {
        for (final c in DocumentCategory.values) c: counts[c.wire] as int? ?? 0,
      },
      recent: _documents(json['recent']),
    );
  }

  @override
  Future<HealthDocument> get(String id) async =>
      HealthDocument.fromJson(await _api.get('$_base/$id'));

  @override
  Future<HealthDocument> upload(PickedDocument file, DocumentDetails d) async {
    // FormData can be sent only once, so it is built per attempt.
    return HealthDocument.fromJson(
      await _api.postForm(
        _base,
        () => FormData.fromMap({
          'title': d.title,
          'category': d.category.wire,
          if (d.description != null) 'description': d.description,
          if (d.medicationId != null) 'medication_id': d.medicationId,
          'file': MultipartFile.fromBytes(file.bytes, filename: file.name),
        }),
      ),
    );
  }

  @override
  Future<HealthDocument> update(String id, DocumentDetails d) async =>
      HealthDocument.fromJson(
        await _api.patch(
          '$_base/$id',
          body: {
            'title': d.title,
            'category': d.category.wire,
            'description': d.description,
            'medication_id': d.medicationId,
          },
        ),
      );

  @override
  Future<void> delete(String id) async {
    await _api.delete('$_base/$id');
  }

  @override
  Future<Uint8List> download(String id) => _api.getBytes('$_base/$id/file');
}
