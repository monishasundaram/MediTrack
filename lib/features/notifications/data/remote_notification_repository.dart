import '../../../core/network/protected_api.dart';
import '../domain/app_notification.dart';
import '../domain/notification_repository.dart';

class RemoteNotificationRepository implements NotificationRepository {
  RemoteNotificationRepository(this._api);
  final ProtectedApi _api;

  @override
  Future<NotificationFeed> list() async {
    final json = await _api.get('/api/notifications');
    return NotificationFeed(
      items: [
        for (final e in json['items'] as List)
          AppNotification.fromJson(Map<String, dynamic>.from(e as Map)),
      ],
      unreadCount: json['unread_count'] as int,
    );
  }

  @override
  Future<void> markRead(String id) async {
    await _api.post('/api/notifications/$id/read');
  }

  @override
  Future<void> markAllRead() async {
    await _api.post('/api/notifications/read-all');
  }
}
