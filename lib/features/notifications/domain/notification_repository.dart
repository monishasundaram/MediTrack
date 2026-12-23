import 'app_notification.dart';

abstract interface class NotificationRepository {
  Future<NotificationFeed> list();
  Future<void> markRead(String id);
  Future<void> markAllRead();
}
