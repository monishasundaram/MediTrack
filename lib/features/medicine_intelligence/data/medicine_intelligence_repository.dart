import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/protected_api.dart';
import '../../authentication/presentation/providers/protected_api_provider.dart';

final medicineIntelligenceRepositoryProvider =
    Provider<MedicineIntelligenceRepository>(
      (ref) => MedicineIntelligenceRepository(ref.watch(protectedApiProvider)),
    );

class MedicineIntelligenceRepository {
  MedicineIntelligenceRepository(this._api);
  final ProtectedApi _api;

  Future<Map<String, dynamic>> search(String query) =>
      _api.get('/api/medicine-reference/search', query: {'q': query});

  Future<Map<String, dynamic>> safety(String query) =>
      _api.get('/api/medicine-reference/safety', query: {'q': query});

  Future<Map<String, dynamic>> explain(String query, {required bool consent}) =>
      _api.post(
        '/api/medicine-reference/explain',
        body: {'query': query, 'consent': consent},
      );

  Future<Map<String, dynamic>> extractPrescription(String documentId) =>
      _api.post('/api/documents/$documentId/prescription-ocr');

  Future<Map<String, dynamic>> searchReviewedPrescription(
    String documentId,
    String medicineName,
  ) => _api.post(
    '/api/documents/$documentId/prescription-search',
    body: {'medicine_name': medicineName},
  );
}
