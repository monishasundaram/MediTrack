import '../../../core/network/protected_api.dart';

class FamilyRepository {
  FamilyRepository(this._api);
  final ProtectedApi _api;

  Future<List<Map<String, dynamic>>> circles() async =>
      _list(await _api.get('/api/family/circles'));

  Future<Map<String, dynamic>> createCircle(String name) =>
      _api.post('/api/family/circles', body: {'name': name});

  Future<void> renameCircle(String circleId, String name) async {
    await _api.patch('/api/family/circles/$circleId', body: {'name': name});
  }

  Future<void> deleteCircle(String circleId) async {
    await _api.delete('/api/family/circles/$circleId');
  }

  Future<void> leaveCircle(String circleId) async {
    await _api.delete('/api/family/circles/$circleId/members/me');
  }

  Future<void> updateDependent(
    String circleId,
    String dependentId,
    Map<String, dynamic> data,
  ) async {
    await _api.patch(
      '/api/family/circles/$circleId/dependents/$dependentId',
      body: data,
    );
  }

  Future<void> deleteDependent(String circleId, String dependentId) async {
    await _api.delete('/api/family/circles/$circleId/dependents/$dependentId');
  }

  Future<List<Map<String, dynamic>>> members(String circleId) async =>
      _list(await _api.get('/api/family/circles/$circleId/members'));

  Future<List<Map<String, dynamic>>> invitations(String circleId) async =>
      _list(await _api.get('/api/family/circles/$circleId/invitations'));

  Future<List<Map<String, dynamic>>> pendingInvitations() async =>
      _list(await _api.get('/api/family/invitations/pending'));

  Future<Map<String, dynamic>> invite({
    required String circleId,
    required String email,
    required String role,
    required Map<String, dynamic> permissions,
  }) => _api.post(
    '/api/family/circles/$circleId/invitations',
    body: {
      'email': email,
      'role': role,
      'permissions': permissions,
      'expires_in_hours': 72,
    },
  );

  Future<void> revokeInvitation(String circleId, String invitationId) async {
    await _api.post(
      '/api/family/circles/$circleId/invitations/$invitationId/revoke',
    );
  }

  Future<void> removeMember(String circleId, String memberId) async {
    await _api.delete('/api/family/circles/$circleId/members/$memberId');
  }

  Future<void> updateMember(
    String circleId,
    String memberId,
    Map<String, dynamic> permissions,
  ) async {
    await _api.patch(
      '/api/family/circles/$circleId/members/$memberId',
      body: permissions,
    );
  }

  Future<void> acceptInvitation(String token) async {
    await _api.post('/api/family/invitations/accept', body: {'token': token});
  }

  Future<List<Map<String, dynamic>>> dependents(String circleId) async =>
      _list(await _api.get('/api/family/circles/$circleId/dependents'));

  Future<Map<String, dynamic>> createDependent(
    String circleId,
    Map<String, dynamic> data,
  ) => _api.post('/api/family/circles/$circleId/dependents', body: data);

  Future<void> updateConsent(
    String circleId,
    Map<String, dynamic> consent,
  ) async {
    await _api.patch('/api/family/circles/$circleId/consent', body: consent);
  }

  Future<List<Map<String, dynamic>>> sharedMedications(String circleId) async =>
      _list(await _api.get('/api/family/circles/$circleId/shared/medications'));

  Future<List<Map<String, dynamic>>> sharedAppointments(
    String circleId,
  ) async => _list(
    await _api.get('/api/family/circles/$circleId/shared/appointments'),
  );

  Future<List<Map<String, dynamic>>> sharedAdherence(String circleId) async =>
      _list(await _api.get('/api/family/circles/$circleId/shared/adherence'));

  Future<List<Map<String, dynamic>>> sharedDocuments(String circleId) async =>
      _list(await _api.get('/api/family/circles/$circleId/shared/documents'));

  static List<Map<String, dynamic>> _list(Map<String, dynamic> json) => [
    for (final item in json['items'] is List ? json['items'] as List : const [])
      Map<String, dynamic>.from(item as Map),
  ];
}
