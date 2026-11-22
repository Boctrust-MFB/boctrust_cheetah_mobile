import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/app_router.dart';
import '../app/navigators.dart';
import '../app/update/app_update_controller.dart';
import '../module/onboarding/service/biometric_login_nudge.dart';
import '../module/savings/model/savings_reminder.dart';
import '../module/savings/service/savings_reminder_service.dart';

typedef NotificationActionRun = Future<void> Function(String? argument);

/// What a local-notification tap runs for a given `action`.
class NotificationActionHandler {
  const NotificationActionHandler({
    required this.run,
    this.requiresSession = true,
  });

  final NotificationActionRun run;

  /// Whether the tap waits for an authenticated session before running.
  final bool requiresSession;
}

/// The single registration point for notification actions, keyed by the
/// payload `action`, like the route table.
final notificationActionHandlersProvider =
    Provider<Map<String, NotificationActionHandler>>(
      (ref) => {
        AppUpdateController.notificationAction: NotificationActionHandler(
          requiresSession: false,
          run: (_) =>
              ref.read(appUpdateControllerProvider.notifier).openStore(),
        ),
        biometricLoginNudgeAction: NotificationActionHandler(
          run: (_) => pushTo<void>(AppRoutes.securitySettings),
        ),
        savingsReminderAction: NotificationActionHandler(
          run: (argument) =>
              ref.read(savingsReminderServiceProvider).openFromTap(argument),
        ),
      },
    );
