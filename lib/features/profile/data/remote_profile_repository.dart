import '../../../core/network/protected_api.dart';
import '../domain/profile_repository.dart';
import '../domain/user_profile.dart';

class RemoteProfileRepository implements ProfileRepository {
  RemoteProfileRepository(this._api);
  final ProtectedApi _api;

  @override
  Future<UserProfile> me() async =>
      UserProfile.fromJson(await _api.get('/api/users/me'));
}
