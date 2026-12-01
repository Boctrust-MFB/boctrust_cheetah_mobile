import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'app/app_router.dart';
import 'app/error_handlers.dart';
import 'app/services.dart';
import 'app/update/shorebird_patch_service.dart';
import 'helper/fcm_service.dart';
import 'helper/firebase_bootstrap.dart';
import 'helper/local_notification_service.dart';
import 'helper/notification_delivery.dart';
import 'module/app_flow/app_ui.dart' show BocBrandMark;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'IBM Plex Sans',
    ], await rootBundle.loadString('assets/font/IBMPlexSans-LICENSE.txt'));
  });
  // Never awaited: the Shorebird patch check must not delay startup.
  shorebirdPatchService.startEarly();
  final earlyErrors = EarlyErrorBuffer()..install();
  AppBootstrap.initialize();
  // Cached while the native splash shows, so Flutter's first splash frame
  // already has the mark.
  final brandMarkReady = BocBrandMark.precache();

  var firebaseReady = false;
  try {
    await initializeFirebase();
    firebaseReady = true;
  } catch (_) {
    firebaseReady = false;
  }

  final errorReporter = await createErrorReporter(firebaseReady: firebaseReady);
  installErrorHandlers(errorReporter);
  AppRouter.reporter = errorReporter;
  for (final e in earlyErrors.drain()) {
    errorReporter.recordUncaught(
      e.error,
      e.stack,
      origin: e.origin,
      details: e.details,
    );
  }

  // Taps are routed by AuthFlowListener once authentication is ready; a
  // failed initialization leaves an inert service and never blocks startup.
  final notifications = LocalNotificationService();
  appNotificationService = notifications;
  await notifications.initialize();
  if (firebaseReady) {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    displayForegroundMessages(FCMService().onMessage, notifications);
  }
  final preferences = await SharedPreferences.getInstance();
  await brandMarkReady;
  runApp(
    CheetahApp(
      preferences: preferences,
      firebaseReady: firebaseReady,
      errorReporter: errorReporter,
      notifications: notifications,
    ),
  );
}
