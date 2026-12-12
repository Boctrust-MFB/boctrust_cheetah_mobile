import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../firebase_remote_config_service.dart';
import 'update_policy.dart';

/// Null on web, desktop and debug builds, where update checks never run.
UpdatePlatform? currentUpdatePlatform() {
  if (kIsWeb || kDebugMode) return null;
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      return UpdatePlatform.android;
    case TargetPlatform.iOS:
      return UpdatePlatform.ios;
    default:
      return null;
  }
}

final updatePolicyServiceProvider = Provider<UpdatePolicyService>((ref) {
  return UpdatePolicyService(
    remoteConfig: ref.watch(firebaseRemoteConfigServiceProvider),
  );
});

class UpdatePolicyService {
  UpdatePolicyService({required this.remoteConfig});

  final FirebaseRemoteConfigService remoteConfig;

  Future<UpdatePolicy?> loadPolicy(UpdatePlatform platform) async {
    if (!remoteConfig.firebaseReady) return null;
    try {
      await remoteConfig.fetchAndActivate();
      final config = await remoteConfig.config();
      final decoded = _decode(config.getString(RemoteConfigKeys.updatePolicy));
      return UpdatePolicy.fromJson(decoded, platform);
    } catch (_) {
      return null;
    }
  }

  Future<bool> scanPromoEnabled() async {
    if (!remoteConfig.firebaseReady) return false;
    try {
      final config = await remoteConfig.config();
      return config.getBool(RemoteConfigKeys.scanPromo);
    } catch (_) {
      return false;
    }
  }

  /// Emits after a real-time config update has been activated.
  Stream<void> get updates => remoteConfig.updates;

  Future<InstalledRelease?> installedRelease() async {
    final platform = currentUpdatePlatform();
    if (platform == null) return null;
    try {
      final info = await PackageInfo.fromPlatform();
      final version = AppVersion.tryParse(info.version);
      final build = int.tryParse(info.buildNumber);
      if (version == null || build == null) return null;
      return InstalledRelease(
        platform: platform,
        version: version,
        build: build,
        packageName: info.packageName,
      );
    } catch (_) {
      return null;
    }
  }
}

Object? _decode(String raw) {
  try {
    return jsonDecode(raw);
  } catch (_) {
    return null;
  }
}
