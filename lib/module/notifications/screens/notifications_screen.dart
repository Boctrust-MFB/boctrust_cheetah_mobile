import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../app_flow/app_ui.dart';
import '../../onboarding/provider/auth_session_provider.dart';
import '../model/user_notification_models.dart';
import '../provider/user_notification_providers.dart';

const _loadingLabel = 'Loading notifications';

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
      barrierColor: BocStagedFocus.barrierColor(BocModalEmphasis.routine),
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
            BocSkeletonHandoff(
              identity: ref.watch(authSessionProvider)?.userId ?? '',
              loading: state.isLoading && page == null,
              skeleton: const _NotificationsSkeleton(),
              loadingLabel: _loadingLabel,
              // Only notifications fade in; the empty and error cards appear
              // at once.
              animateContent: items.isNotEmpty,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                    _NotificationCard(
                      onTap: () => _open(n),
                      leading: Icon(
                        n.isRead
                            ? IconsaxPlusLinear.notification
                            : IconsaxPlusBold.notification,
                        color: n.isRead
                            ? colors.textTertiary
                            : colors.goldStrong,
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
                      trailing: IconButton(
                        tooltip: 'Delete',
                        onPressed: _busy.contains(n.id)
                            ? null
                            : () => _delete(n),
                        icon: const Icon(IconsaxPlusLinear.trash),
                      ),
                    ),
                ],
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

/// One notification's card frame, shared by the loading cards so the
/// handoff keeps the list's shape.
class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.onTap,
  });

  final Widget leading;
  final Widget title;
  final Widget subtitle;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: BocSpace.sm),
    child: ListTile(
      onTap: onTap,
      leading: leading,
      title: title,
      subtitle: subtitle,
      isThreeLine: true,
      trailing: trailing,
    ),
  );
}

/// Notification cards while the first page loads. The handoff around it owns
/// the loading announcement.
class _NotificationsSkeleton extends StatelessWidget {
  const _NotificationsSkeleton();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tiles = ListTileTheme.of(context);
    final iconSize = IconTheme.of(context).size ?? 24;
    final title = tiles.titleTextStyle ?? theme.textTheme.bodyLarge;
    final subtitle = tiles.subtitleTextStyle ?? theme.textTheme.bodyMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < 4; i++)
          _NotificationCard(
            leading: AppShimmerBlock(
              width: iconSize,
              height: iconSize,
              radius: iconSize / 2,
            ),
            title: AppShimmerLine(style: title, width: 150),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppShimmerLine(style: subtitle, width: 210),
                AppShimmerLine(style: subtitle, width: 90),
              ],
            ),
            // The delete button's 48 px slot.
            trailing: const SizedBox.square(dimension: BocSpace.minTouch),
          ),
      ],
    );
  }
}
