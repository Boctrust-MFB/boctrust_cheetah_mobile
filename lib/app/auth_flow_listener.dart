import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../helper/app_open_recency.dart';
import '../helper/fcm_service.dart';
import '../helper/local_notification_service.dart';
import '../helper/notification_actions.dart';
import '../helper/notification_navigator.dart';
import '../module/account/provider/account_preferences_provider.dart';
import '../module/core_banking/provider/biometric_transfer_provider.dart';
import '../module/onboarding/provider/auth_session_provider.dart';
import '../module/onboarding/provider/biometric_login_provider.dart';
import '../module/onboarding/provider/fcm_token_provider.dart';
import '../module/onboarding/service/biometric_login_nudge.dart';
import '../module/savings/service/savings_reminder_service.dart';
import 'api_logger.dart';
import 'app_router.dart';
import 'auth_navigation_provider.dart';
import 'navigators.dart';
import 'route_arguments.dart';

class AuthFlowListener extends ConsumerStatefulWidget {
  const AuthFlowListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AuthFlowListener> createState() => _AuthFlowListenerState();
}

class _AuthFlowListenerState extends ConsumerState<AuthFlowListener>
    with WidgetsBindingObserver {
  bool _scheduled = false;
  int? _handlingId;
  bool _checkedInitialNotification = false;
  bool _authenticatedDestinationReady = false;
  Map<String, dynamic>? _pendingNotification;
  bool _backgrounded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A background launch (for a push) is not an open: the first resume is.
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      unawaited(ref.read(appOpenRecencyProvider).recordColdLaunch());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A biometric prompt only makes the app inactive; that is not an open.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgrounded = true;
    } else if (state == AppLifecycleState.resumed && _backgrounded) {
      _backgrounded = false;
      unawaited(_recordForegroundOpen());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(appOpenRecencyProvider).recordColdLaunch());
    }
    if (state == AppLifecycleState.resumed &&
        ref.read(authSessionProvider) != null) {
      ref.read(fcmTokenProvider.notifier).registerAfterBootstrap();
      unawaited(ref.read(savingsReminderServiceProvider).sync());
      if (_authenticatedDestinationReady) {
        unawaited(ref.read(biometricLoginNudgeProvider).sync());
      }
    }
  }

  Future<void> _recordForegroundOpen() async {
    final result = await ref
        .read(appOpenRecencyProvider)
        .recordForegroundOpen();
    if (!mounted || result == AppOpenRecencyResult.eligible) return;
    await Future.wait([
      if (ref.exists(biometricLoginProvider))
        ref.read(biometricLoginProvider.notifier).revokeForRecency(),
      if (ref.exists(biometricApprovalProvider))
        ref.read(biometricApprovalProvider.notifier).revokeForRecency(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<List<AuthNavigationIntent>>(authNavigationProvider, (_, next) {
      if (next.isNotEmpty) _scheduleDrain();
    });
    ref.listen<AsyncValue<String>>(fcmTokenRefreshProvider, (_, next) {
      next.whenData((token) {
        if (ref.read(authSessionProvider) != null) {
          ref.read(fcmTokenProvider.notifier).registerRefreshedToken(token);
        }
      });
    });
    ref.listen(fcmNotificationOpenedProvider, (_, next) {
      next.whenData((message) => _dispatchRemoteNotification(message.data));
    });
    ref.listen(localNotificationTapProvider, (_, next) {
      next.whenData(_dispatchNotification);
    });
    ref.listen(
      notificationPreferencesProvider.select((p) => p.savingsReminders),
      (_, _) => unawaited(ref.read(savingsReminderServiceProvider).sync()),
    );
    ref.listen(authSessionProvider, (previous, next) {
      if (previous != null && next == null) {
        _authenticatedDestinationReady = false;
        _pendingNotification = null;
      }
    });
    if (!_checkedInitialNotification) {
      _checkedInitialNotification = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _checkInitialNotifications(),
      );
    }
    if (ref.read(authNavigationProvider).isNotEmpty) _scheduleDrain();
    return widget.child;
  }

  /// Dispatches the notification that launched the app, from either the
  /// local plugin (single-use per process) or Firebase.
  Future<void> _checkInitialNotifications() async {
    if (!mounted) return;
    try {
      final local = await ref
          .read(localNotificationServiceProvider)
          ?.getInitialTapPayload();
      if (local != null && mounted) _dispatchNotification(local);
    } catch (_) {
      // Notification-open failures never affect auth or app bootstrap.
    }
    if (!mounted || !ref.read(firebaseReadyProvider)) return;
    try {
      final message = await ref.read(fcmServiceProvider).getInitialMessage();
      if (message == null || !mounted) return;
      _dispatchRemoteNotification(message.data);
    } catch (_) {
      // Notification-open failures never affect auth or app bootstrap.
    }
  }

  /// FCM data never reaches the action registry: only local payloads may
  /// carry an action.
  void _dispatchRemoteNotification(Map<String, dynamic> data) =>
      _dispatchNotification(Map<String, dynamic>.from(data)..remove('action'));

  void _dispatchNotification(Map<String, dynamic> payload) {
    final action = payload['action'];
    if (action is String) {
      final handler = ref.read(notificationActionHandlersProvider)[action];
      if (handler == null) {
        apiLogger.w('Dropped notification with unknown action');
        return;
      }
      if (!handler.requiresSession) {
        _runAction(handler, payload);
        return;
      }
    }
    if (ref.read(authSessionProvider) == null ||
        !_authenticatedDestinationReady) {
      _pendingNotification = Map<String, dynamic>.from(payload);
      return;
    }
    _deliver(payload);
  }

  void _markAuthenticatedDestinationReady() {
    if (ref.read(authSessionProvider) == null) return;
    _authenticatedDestinationReady = true;
    unawaited(ref.read(savingsReminderServiceProvider).sync());
    unawaited(ref.read(biometricLoginNudgeProvider).sync());
    final payload = _pendingNotification;
    if (payload == null) return;
    _pendingNotification = null;
    _dispatchNotification(payload);
  }

  void _deliver(Map<String, dynamic> payload) {
    final action = payload['action'];
    final handler = action is String
        ? ref.read(notificationActionHandlersProvider)[action]
        : null;
    if (handler != null) {
      _runAction(handler, payload);
    } else {
      unawaited(NotificationNavigator.dispatch(payload));
    }
  }

  void _runAction(
    NotificationActionHandler handler,
    Map<String, dynamic> payload,
  ) {
    final argument = payload['id'];
    unawaited(
      handler.run(argument is String ? argument : null).catchError((
        Object error,
      ) {
        apiLogger.w('Notification action failed: ${error.runtimeType}');
      }),
    );
  }

  void _scheduleDrain() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _drain();
    });
  }

  void _drain() {
    final queue = ref.read(authNavigationProvider);
    if (queue.isEmpty) return;
    final intent = queue.first;
    if (_handlingId == intent.id) return;

    final navigator = rootNavigatorKey.currentState;
    if (navigator == null) {
      _scheduleDrain();
      return;
    }

    _handlingId = intent.id;
    final route = _routeFor(intent.destination);
    final arguments = AppRouteArguments(
      message: intent.message,
      messageTone: intent.messageTone,
    );
    switch (intent.mode) {
      case AuthNavigationMode.push:
        navigator.pushNamed(route, arguments: arguments);
      case AuthNavigationMode.replace:
        navigator.pushReplacementNamed(route, arguments: arguments);
      case AuthNavigationMode.clearStack:
        navigator.pushNamedAndRemoveUntil(
          route,
          (route) => false,
          arguments: arguments,
        );
    }
    ref.read(authNavigationProvider.notifier).acknowledge(intent.id);
    _handlingId = null;
    final remaining = ref.read(authNavigationProvider);
    if (intent.destination == AuthDestination.home && remaining.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _markAuthenticatedDestinationReady();
      });
    }
    if (remaining.isNotEmpty) _scheduleDrain();
  }

  String _routeFor(AuthDestination destination) => switch (destination) {
    AuthDestination.bootstrap => AppRoutes.bootstrap,
    AuthDestination.onboarding => AppRoutes.onboarding,
    AuthDestination.verificationMethod => AppRoutes.verificationMethod,
    AuthDestination.signupOtp => AppRoutes.otp,
    AuthDestination.createPassword => AppRoutes.createPassword,
    AuthDestination.login => AppRoutes.login,
    AuthDestination.passwordReset => AppRoutes.passwordReset,
    AuthDestination.newDeviceOtp => AppRoutes.newDeviceOtp,
    AuthDestination.createFirstPin => AppRoutes.createFirstPin,
    AuthDestination.home => AppRoutes.home,
  };
}
