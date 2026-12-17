import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app_router.dart';
import 'app/error_reporting.dart';
import 'app/auth_flow_listener.dart';
import 'app/inactivity_guard.dart';
import 'app/navigators.dart';
import 'app/preferences.dart';
import 'app/security/security_gates.dart';
import 'app/theme.dart';
import 'app/theme_controller.dart';
import 'app/tap_haptics.dart';
import 'app/update/shorebird_patch_banner.dart';
import 'app/update/shorebird_patch_scope.dart';
import 'app/update/update_gate.dart';
import 'helper/fcm_service.dart';
import 'helper/local_notification_service.dart';
import 'module/account/provider/account_preferences_provider.dart';

class CheetahApp extends StatelessWidget {
  const CheetahApp({
    super.key,
    required this.preferences,
    this.firebaseReady = false,
    this.notifications,
    this.errorReporter = const NoopErrorReporter(),
    this.overrides = const [],
    this.initialRoute = AppRoutes.initial,
  });

  final SharedPreferences preferences;
  final bool firebaseReady;
  final LocalNotificationService? notifications;
  final AppErrorReporter errorReporter;
  final List<dynamic> overrides;
  final String initialRoute;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        firebaseReadyProvider.overrideWithValue(firebaseReady),
        errorReporterProvider.overrideWithValue(errorReporter),
        localNotificationServiceProvider.overrideWithValue(notifications),
        ...overrides,
      ],
      child: AuthFlowListener(
        child: AppUpdateScope(
          child: _CheetahMaterialApp(initialRoute: initialRoute),
        ),
      ),
    );
  }
}

class CheetahTestApp extends StatelessWidget {
  const CheetahTestApp({
    super.key,
    required this.preferences,
    this.overrides = const [],
    this.initialRoute = AppRoutes.initial,
  });

  final SharedPreferences preferences;
  final List<dynamic> overrides;
  final String initialRoute;

  @override
  Widget build(BuildContext context) => CheetahApp(
    preferences: preferences,
    overrides: overrides,
    initialRoute: initialRoute,
  );
}

class _CheetahMaterialApp extends ConsumerWidget {
  const _CheetahMaterialApp({required this.initialRoute});

  final String initialRoute;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeControllerProvider).themeMode;
    final accessibility = ref.watch(accessibilityPreferencesProvider);
    return MaterialApp(
      title: 'Cheetah',
      debugShowCheckedModeBanner: false,
      navigatorKey: rootNavigatorKey,
      theme: CheetahTheme.theme(
        Brightness.light,
        highContrast: accessibility.highContrast,
      ),
      darkTheme: CheetahTheme.theme(
        Brightness.dark,
        highContrast: accessibility.highContrast,
      ),
      themeMode: themeMode,
      initialRoute: initialRoute,
      navigatorObservers: [RouteTracker()],
      onGenerateRoute: AppRouter.onGenerateRoute,
      onUnknownRoute: AppRouter.onUnknownRoute,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: CheetahTheme.clampTextScaler(
              media.textScaler,
              preferenceMultiplier: accessibility.textSize.multiplier,
            ),
            boldText: media.boldText || accessibility.boldText,
            highContrast: media.highContrast || accessibility.highContrast,
          ),
          // Keep debug sessions open during development. Profile and release
          // builds retain the normal inactivity warning and sign-out. A
          // required update covers every route; the guard keeps running.
          // Security first: while it blocks, no route exists beneath it.
          child: TapHaptics(
            child: SecurityRootGate(
              child: UpdateGate(
                child: ShorebirdPatchScope(
                  child: ShorebirdPatchBanner(
                    child: kDebugMode ? child! : InactivityGuard(child: child!),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
