import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/services.dart';
import '../../../app/session_scoped_notifier.dart';
import '../../onboarding/provider/auth_session_provider.dart';
import '../model/user_notification_models.dart';
import '../service/user_notification_service.dart';

final unreadNotificationCountProvider =
    NotifierProvider<UnreadNotificationCountNotifier, NotifierState<int>>(
      UnreadNotificationCountNotifier.new,
    );

/// The badge on the Home bell.
class UnreadNotificationCountNotifier extends SessionScopedNotifier<int> {
  @override
  String get failureMessage => 'Unable to load your notifications.';

  @override
  Future<NotifierState<int>> fetch() =>
      ref.read(userNotificationServiceProvider).unreadCount();

  void set(int count) => state = NotifierState.done(count < 0 ? 0 : count);
}

final userNotificationsProvider =
    NotifierProvider<
      UserNotificationsNotifier,
      NotifierState<UserNotificationPage>
    >(UserNotificationsNotifier.new);

/// The inbox. [load] fetches the first page; [loadMore] appends the next.
class UserNotificationsNotifier
    extends SessionScopedNotifier<UserNotificationPage> {
  bool _loadingMore = false;

  @override
  String get failureMessage => 'Unable to load your notifications.';

  @override
  Future<NotifierState<UserNotificationPage>> fetch() =>
      ref.read(userNotificationServiceProvider).list();

  bool get isLoadingMore => _loadingMore;

  Future<void> loadMore() async {
    final current = state.data;
    if (current == null || !current.hasMore || _loadingMore) return;
    final token = ref.read(authSessionProvider)?.accessToken;
    _loadingMore = true;
    try {
      final next = await ref
          .read(userNotificationServiceProvider)
          .list(page: current.page + 1);
      final page = next.data;
      if (page == null || !_sameSession(token) || state.data != current) {
        return;
      }
      final seen = {for (final n in current.items) n.id};
      state = NotifierState.done(
        UserNotificationPage(
          items: List.unmodifiable([
            ...current.items,
            for (final n in page.items)
              if (!seen.contains(n.id)) n,
          ]),
          page: page.page,
          totalPages: page.totalPages,
        ),
      );
    } finally {
      _loadingMore = false;
    }
  }

  /// Marks one read on the server, then locally. Null on success.
  Future<String?> markRead(String id) async {
    final token = ref.read(authSessionProvider)?.accessToken;
    final result = await ref.read(userNotificationServiceProvider).markRead(id);
    if (result.status != ServiceStatus.success) {
      return result.message ?? 'We could not update this notification.';
    }
    if (_sameSession(token)) {
      _replace((n) => n.id == id ? n.asRead() : n);
      _refreshBadge();
    }
    return null;
  }

  /// Null on success, otherwise the message to show.
  Future<String?> markAllRead() async {
    final token = ref.read(authSessionProvider)?.accessToken;
    final result = await ref
        .read(userNotificationServiceProvider)
        .markAllRead();
    if (result.status != ServiceStatus.success) {
      return result.message ?? 'We could not mark your notifications read.';
    }
    if (_sameSession(token)) {
      _replace((n) => n.asRead());
      ref.read(unreadNotificationCountProvider.notifier).set(0);
    }
    return null;
  }

  /// Removes one after the server confirms. Null on success.
  Future<String?> delete(String id) async {
    final token = ref.read(authSessionProvider)?.accessToken;
    final result = await ref.read(userNotificationServiceProvider).delete(id);
    if (result.status != ServiceStatus.success) {
      return result.message ?? 'We could not delete this notification.';
    }
    if (_sameSession(token)) {
      final current = state.data;
      if (current != null) {
        state = NotifierState.done(
          UserNotificationPage(
            items: List.unmodifiable([
              for (final n in current.items)
                if (n.id != id) n,
            ]),
            page: current.page,
            totalPages: current.totalPages,
          ),
        );
      }
      _refreshBadge();
    }
    return null;
  }

  bool _sameSession(String? token) =>
      ref.mounted && ref.read(authSessionProvider)?.accessToken == token;

  void _replace(UserNotification Function(UserNotification) change) {
    final current = state.data;
    if (current == null) return;
    state = NotifierState.done(
      UserNotificationPage(
        items: List.unmodifiable(current.items.map(change)),
        page: current.page,
        totalPages: current.totalPages,
      ),
    );
  }

  void _refreshBadge() =>
      unawaited(ref.read(unreadNotificationCountProvider.notifier).load());
}
