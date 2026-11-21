import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/api_endpoints.dart';
import '../../../app/error_reporting.dart';
import '../../../app/network.dart';
import '../../../app/services.dart';
import '../model/user_notification_models.dart';

final userNotificationServiceProvider = Provider<UserNotificationService>(
  (ref) => UserNotificationService(ref.watch(apiServiceProvider)),
);

/// The User Service in-app notification inbox.
class UserNotificationService {
  const UserNotificationService(this._api);
  final ApiService _api;

  static const pageSize = 20;

  static const _listLabel = ApiCallLabel(
    feature: 'notifications',
    action: 'view_notifications',
    stage: 'load',
    endpoint: ApiEndpoints.notifications,
  );
  static const _unreadLabel = ApiCallLabel(
    feature: 'notifications',
    action: 'view_unread_count',
    stage: 'load',
    endpoint: ApiEndpoints.notificationsUnreadCount,
  );
  static const _markAllLabel = ApiCallLabel(
    feature: 'notifications',
    action: 'mark_all_read',
    stage: 'submit',
    endpoint: ApiEndpoints.notificationsMarkAllRead,
  );
  static const _markReadLabel = ApiCallLabel(
    feature: 'notifications',
    action: 'mark_read',
    stage: 'submit',
    endpoint: ApiEndpoints.notificationReadTemplate,
  );
  static const _deleteLabel = ApiCallLabel(
    feature: 'notifications',
    action: 'delete_notification',
    stage: 'submit',
    endpoint: ApiEndpoints.notificationTemplate,
  );

  Future<NotifierState<UserNotificationPage>> list({int page = 1}) async =>
      NotifierState.fromResponse(
        await _api.getData<UserNotificationPage>(
          ApiEndpoints.notifications,
          queryParameters: {'page': page, 'limit': pageSize},
          parser: UserNotificationPage.fromJson,
          requestExtra: {apiCallLabelKey: _listLabel},
        ),
      );

  Future<NotifierState<int>> unreadCount() async => NotifierState.fromResponse(
    await _api.getData<int>(
      ApiEndpoints.notificationsUnreadCount,
      parser: (json) => ((json! as Map)['unreadCount']! as num).toInt(),
      requestExtra: {apiCallLabelKey: _unreadLabel},
    ),
  );

  Future<ServiceResponse<Object?>> markAllRead() => _api.postData<Object?>(
    ApiEndpoints.notificationsMarkAllRead,
    parser: (json) => json,
    requestExtra: {apiCallLabelKey: _markAllLabel},
  );

  Future<ServiceResponse<Object?>> markRead(String id) =>
      _api.patchData<Object?>(
        ApiEndpoints.notificationRead(id),
        parser: (json) => json,
        requestExtra: {apiCallLabelKey: _markReadLabel},
      );

  Future<ServiceResponse<Object?>> delete(String id) =>
      _api.deleteData<Object?>(
        ApiEndpoints.notification(id),
        parser: (json) => json,
        requestExtra: {apiCallLabelKey: _deleteLabel},
      );
}
