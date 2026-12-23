class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAt,
  });

  final String id;
  final String kind; // low_stock | appointment | ...
  final String title;
  final String body;
  final bool isRead;
  final DateTime createdAt;

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: j['id'] as String,
        kind: j['kind'] as String,
        title: j['title'] as String,
        body: j['body'] as String,
        isRead: j['is_read'] as bool,
        createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
      );
}

class NotificationFeed {
  const NotificationFeed({required this.items, required this.unreadCount});
  final List<AppNotification> items;
  final int unreadCount;
}
