import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../app_flow/app_ui.dart';
import '../model/user_notification_models.dart';
import '../provider/user_notification_providers.dart';

/// The in-app notification inbox from the User Service.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final _busy = <String>{};
  bool _markingAll = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refresh());
    });
  }

  Future<void> _refresh() => Future.wait([
    ref.read(userNotificationsProvider.notifier).load(),
    ref.read(unreadNotificationCountProvider.notifier).load(),
  ]);

  void _show(String? error) {
    if (error == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }

  Future<void> _open(UserNotification n) async {
    if (!n.isRead && _busy.add(n.id)) {
      unawaited(
        ref
            .read(userNotificationsProvider.notifier)
            .markRead(n.id)
            .then(_show)
            .whenComplete(() {
              if (mounted) setState(() => _busy.remove(n.id));
            }),
      );
    }
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.all(BocSpace.gutter),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(n.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: BocSpace.xxs),
            Text(
              DateFormat('d MMM yyyy, h:mm a').format(n.createdAt),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: BocSpace.sm),
            Text(n.message),
            const SizedBox(height: BocSpace.lg),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(UserNotification n) async {
    if (!_busy.add(n.id)) return;
    setState(() {});
    try {
      final error = await ref
          .read(userNotificationsProvider.notifier)
          .delete(n.id);
      _show(error ?? 'Notification deleted.');
    } finally {
      if (mounted) setState(() => _busy.remove(n.id));
    }
  }

  Future<void> _markAllRead() async {
    setState(() => _markingAll = true);
    try {
      _show(await ref.read(userNotificationsProvider.notifier).markAllRead());
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.of(context);
    final state = ref.watch(userNotificationsProvider);
    final notifier = ref.read(userNotificationsProvider.notifier);
    final page = state.data;
    final items = page?.items ?? const <UserNotification>[];
    final anyUnread = items.any((n) => !n.isRead);
    final colors = context.bocColors;
    return AppScaffold(
      title: 'Notifications',
      activeSection: AppSection.home,
      onBack: navigator.maybePop,
      // A tab replaces this page with the section hub.
      onSectionSelected: (section) => replaceWithSection(context, section),
      actions: [
        if (anyUnread)
          IconButton(
            tooltip: 'Mark all as read',
            onPressed: _markingAll ? null : _markAllRead,
            icon: const Icon(IconsaxPlusLinear.tick_circle),
          ),
      ],
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            BocSpace.gutter,
            0,
            BocSpace.gutter,
            BocSpace.lg,
          ).clearOfNav(context),
          children: [
            if (state.isLoading && page == null)
              const ApiLoadingSection(label: 'Loading notifications'),
            if (state.isError)
              ApiStateCard(
                title: 'Notifications unavailable',
                message: state.message ?? 'We could not load them.',
                tone: ApiStateTone.error,
                actionLabel: 'Retry',
                onAction: _refresh,
              ),
            if (state.isDone && items.isEmpty)
              const ApiStateCard(
                title: 'No notifications yet',
                message: 'Updates about your account will appear here.',
                tone: ApiStateTone.info,
              ),
            for (final n in items)
              Card(
                margin: const EdgeInsets.only(bottom: BocSpace.sm),
                child: ListTile(
                  onTap: () => _open(n),
                  leading: Icon(
                    n.isRead
                        ? IconsaxPlusLinear.notification
                        : IconsaxPlusBold.notification,
                    color: n.isRead ? colors.textTertiary : colors.goldStrong,
                  ),
                  title: Text(
                    n.title,
                    style: n.isRead
                        ? null
                        : const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${n.message}\n'
                    '${DateFormat('d MMM, h:mm a').format(n.createdAt)}',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  isThreeLine: true,
                  trailing: IconButton(
                    tooltip: 'Delete',
                    onPressed: _busy.contains(n.id) ? null : () => _delete(n),
                    icon: const Icon(IconsaxPlusLinear.trash),
                  ),
                ),
              ),
            if (page?.hasMore ?? false)
              Center(
                child: TextButton(
                  onPressed: notifier.isLoadingMore
                      ? null
                      : () => notifier.loadMore().whenComplete(() {
                          if (mounted) setState(() {});
                        }),
                  child: const Text('Load more'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
