import 'dart:async';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../helper/fcm_service.dart';

/// Remote Config keys and their in-app defaults. Every consumer's defaults
/// live here, so no consumer can overwrite another's.
abstract final class RemoteConfigKeys {
  static const updatePolicy = 'app_update_policy_v1';
  static const scanPromo = 'scan_to_pay_promo_enabled';
  static const securityPolicy = 'app_security_policy_v1';

  static const updatePolicyDefault =
      '{"android":{"enabled":false},"ios":{"enabled":false}}';

  /// Not a valid policy, so it parses as closed: access stays denied until
  /// a real policy is fetched.
  static const securityPolicyDefault = '{}';

  static const defaults = <String, Object>{
    updatePolicy: updatePolicyDefault,
    scanPromo: false,
    securityPolicy: securityPolicyDefault,
  };
}

/// Fetch timeout and the normal minimum interval between fetches.
/// Real-time updates arrive regardless of the interval.
const _fetchTimeout = Duration(seconds: 10);
const _minimumFetchInterval = Duration(hours: 1);

final firebaseRemoteConfigServiceProvider =
    Provider<FirebaseRemoteConfigService>(
      (ref) => FirebaseRemoteConfigService(
        firebaseReady: ref.watch(firebaseReadyProvider),
      ),
    );

/// The one place that sets Remote Config defaults and settings, fetches,
/// and listens for real-time updates.
class FirebaseRemoteConfigService {
  FirebaseRemoteConfigService({required this.firebaseReady});

  final bool firebaseReady;

  Future<FirebaseRemoteConfig>? _setup;

  /// The configured instance. Throws when Firebase is not ready.
  Future<FirebaseRemoteConfig> config() {
    if (!firebaseReady) {
      return Future.error(StateError('Firebase is not ready'));
    }
    final existing = _setup;
    if (existing != null) return existing;
    final setup = () async {
      final config = FirebaseRemoteConfig.instance;
      await config.setDefaults(RemoteConfigKeys.defaults);
      await config.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: _fetchTimeout,
          minimumFetchInterval: _minimumFetchInterval,
        ),
      );
      return config;
    }();
    _setup = setup;
    // A failed setup is not cached, so a later call retries it.
    unawaited(
      setup.then<void>(
        (_) {},
        onError: (Object _) {
          if (identical(_setup, setup)) _setup = null;
        },
      ),
    );
    return setup;
  }

  /// Fetches and activates. [force] skips the minimum interval, for the
  /// fetch right after the custom signals change. True when the backend
  /// answered; false when the already-active values remain.
  Future<bool> fetchAndActivate({bool force = false}) async {
    try {
      final config = await this.config();
      if (force) {
        await config.setConfigSettings(
          RemoteConfigSettings(
            fetchTimeout: _fetchTimeout,
            minimumFetchInterval: Duration.zero,
          ),
        );
      }
      try {
        await config.fetchAndActivate();
      } finally {
        if (force) {
          await config.setConfigSettings(
            RemoteConfigSettings(
              fetchTimeout: _fetchTimeout,
              minimumFetchInterval: _minimumFetchInterval,
            ),
          );
        }
      }
      return config.lastFetchStatus == RemoteConfigFetchStatus.success;
    } catch (_) {
      return false;
    }
  }

  /// Emits after a real-time config update has been activated.
  Stream<void> get updates {
    if (!firebaseReady) return const Stream<void>.empty();
    late StreamController<void> controller;
    StreamSubscription<RemoteConfigUpdate>? sub;
    controller = StreamController<void>.broadcast(
      onListen: () async {
        try {
          final config = await this.config();
          if (controller.isClosed) return;
          sub ??= config.onConfigUpdated.listen((_) async {
            try {
              await config.activate();
              if (!controller.isClosed) controller.add(null);
            } catch (_) {}
          }, onError: (_) {});
        } catch (_) {}
      },
      onCancel: () async {
        await sub?.cancel();
        sub = null;
      },
    );
    return controller.stream;
  }
}
