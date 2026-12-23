import 'dart:typed_data';

const maxDocumentBytes = 10 * 1024 * 1024;
const allowedExtensions = ['pdf', 'jpg', 'jpeg', 'png'];

enum DocumentCategory {
  prescription('prescription', 'Prescriptions'),
  labReport('lab_report', 'Lab Reports'),
  medicalRecord('medical_record', 'Medical Records'),
  doctorNote('doctor_note', 'Doctor Notes'),
  other('other', 'Other Documents');

  const DocumentCategory(this.wire, this.label);
  final String wire; // value used by the API
  final String label;

  static DocumentCategory parse(Object? v) => values.firstWhere(
        (c) => c.wire == v,
        orElse: () => DocumentCategory.other,
      );
}

class HealthDocument {
  const HealthDocument({
    required this.id,
    required this.title,
    required this.category,
    required this.fileName,
    required this.contentType,
    required this.fileSize,
    required this.uploadedAt,
    this.description,
    this.medicationId,
  });

  final String id;
  final String title;
  final String? description;
  final DocumentCategory category;
  final String fileName;
  final String contentType;
  final int fileSize;
  final String? medicationId;
  final DateTime uploadedAt; // UTC instant

  bool get isPdf => contentType == 'application/pdf';

  factory HealthDocument.fromJson(Map<String, dynamic> j) => HealthDocument(
        id: j['id'] as String,
        title: j['title'] as String,
        description: j['description'] as String?,
        category: DocumentCategory.parse(j['category']),
        fileName: j['file_name'] as String,
        contentType: j['content_type'] as String,
        fileSize: j['file_size'] as int,
        medicationId: j['medication_id'] as String?,
        uploadedAt: DateTime.parse(j['created_at'] as String),
      );
}

class DocumentPage {
  const DocumentPage({required this.items, required this.total});
  final List<HealthDocument> items;
  final int total;
}

class DocumentSummary {
  const DocumentSummary({
    required this.total,
    required this.byCategory,
    required this.recent,
  });

  final int total;
  final Map<DocumentCategory, int> byCategory;
  final List<HealthDocument> recent;
}

typedef DocumentFilter = ({
  DocumentCategory? category,
  String query,
  DateTime? from,
  DateTime? to,
});

/// A file chosen on the phone, not uploaded yet.
class PickedDocument {
  const PickedDocument({required this.name, required this.bytes});
  final String name;
  final Uint8List bytes;

  String get extension =>
      name.contains('.') ? name.split('.').last.toLowerCase() : '';
  bool get isPdf => extension == 'pdf';
}

/// The fields a user can edit.
class DocumentDetails {
  const DocumentDetails({
    required this.title,
    required this.category,
    this.description,
    this.medicationId,
  });

  final String title;
  final String? description;
  final DocumentCategory category;
  final String? medicationId;
}
