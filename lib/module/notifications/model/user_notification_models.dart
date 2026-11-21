import 'package:equatable/equatable.dart';

Map<String, Object?> _map(Object? value) =>
    Map<String, Object?>.from(value! as Map);

/// One in-app notification from the User Service inbox.
class UserNotification extends Equatable {
  const UserNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.isRead,
    required this.createdAt,
    this.resourceType,
    this.resourceId,
  });

  factory UserNotification.fromJson(Object? value) {
    final json = _map(value);
    return UserNotification(
      id: json['notificationId']! as String,
      type: json['type']! as String,
      title: json['title']! as String,
      message: json['message']! as String,
      isRead: json['status'] == 'read',
      createdAt: DateTime.parse(json['createdAt']! as String).toLocal(),
      resourceType: json['resourceType'] as String?,
      resourceId: json['resourceId'] as String?,
    );
  }

  final String id;
  final String type;
  final String title;
  final String message;
  final bool isRead;
  final DateTime createdAt;
  final String? resourceType;
  final String? resourceId;

  UserNotification asRead() => UserNotification(
    id: id,
    type: type,
    title: title,
    message: message,
    isRead: true,
    createdAt: createdAt,
    resourceType: resourceType,
    resourceId: resourceId,
  );

  @override
  List<Object?> get props => [
    id,
    type,
    title,
    message,
    isRead,
    createdAt,
    resourceType,
    resourceId,
  ];
}

/// One page of the inbox, newest first.
class UserNotificationPage extends Equatable {
  const UserNotificationPage({
    required this.items,
    required this.page,
    required this.totalPages,
  });

  factory UserNotificationPage.fromJson(Object? value) {
    final json = _map(value);
    final pagination = _map(json['pagination']);
    return UserNotificationPage(
      items: List.unmodifiable([
        for (final item in json['items']! as List)
          UserNotification.fromJson(item),
      ]),
      page: (pagination['page']! as num).toInt(),
      totalPages: (pagination['totalPages']! as num).toInt(),
    );
  }

  final List<UserNotification> items;
  final int page;
  final int totalPages;

  bool get hasMore => page < totalPages;

  @override
  List<Object?> get props => [items, page, totalPages];
}
