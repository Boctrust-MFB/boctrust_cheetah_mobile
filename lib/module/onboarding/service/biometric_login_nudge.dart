import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/preferences.dart';
import '../../../helper/local_notification_service.dart';
import '../../../helper/notification_payload.dart';
import '../provider/auth_session_provider.dart';
import '../provider/biometric_login_provider.dart';

/// Tap action that opens Security settings, where biometric login is turned on.
const biometricLoginNudgeAction = 'biometric_login.nudge';

final biometricLoginNudgeProvider = Provider<BiometricLoginNudge>((ref) {
  final nudge = BiometricLoginNudge(ref);
  // Busy phases map to null, so compare against the last settled phase.
  BiometricLoginPhase? settled;
  ref.listen(
    biometricLoginProvider.select(
      (s) =>
          BiometricLoginNudge._settledPhases.contains(s.phase) ? s.phase : null,
    ),
    (_, next) {
      if (next == null || next == settled) return;
      final hadSettled = settled != null;
      settled = next;
      if (hadSettled && ref.read(authSessionProvider) != null) {
        nudge.sync();
      }
    },
    fireImmediately: true,
  );
  return nudge;
});

/// Suggests biometric login once a week while the device supports it and it
/// is off: posts now when none was ever due, then keeps one reminder scheduled
/// for the next due date. Turning biometric login on (or losing support for
/// it) cancels the pending reminder.
class BiometricLoginNudge {
  BiometricLoginNudge(this._ref);

  final Ref _ref;

  SharedPreferences get _prefs => _ref.read(sharedPreferencesProvider);

  static const _settledPhases = {
    BiometricLoginPhase.enabled,
    BiometricLoginPhase.disabled,
    BiometricLoginPhase.unavailable,
  };

  static const _key = 'biometric_login_nudge';
  static const _nextDueKey = 'biometric_login_nudge.next_due';
  static const _interval = Duration(days: 7);
  static const _title = 'Sign in faster';
  static const _body =
      'Turn on biometric login to open your account with your '
      'fingerprint or face instead of your password.';

  static final int _reminderId = NotificationPayload.stableId(_key);

  Future<void>? _running;

  /// Brings the posted and scheduled reminder in line with biometric login.
  /// Overlapping callers share one run.
  Future<void> sync() =>
      _running ??= _sync().whenComplete(() => _running = null);

  Future<void> _sync() async {
    final service = _ref.read(localNotificationServiceProvider);
    if (service == null) return;
    try {
      await _ref.read(biometricLoginProvider.notifier).hydrate();
      final phase = _ref.read(biometricLoginProvider).phase;
      if (phase == BiometricLoginPhase.enabled ||
          phase == BiometricLoginPhase.unavailable) {
        await service.cancelReminder(_reminderId);
        await _prefs.remove(_nextDueKey);
        return;
      }
      // Busy or still loading: leave things as they are until settled.
      if (phase != BiometricLoginPhase.disabled) return;

      final now = DateTime.now();
      var nextDue = _nextDue();
      if (nextDue == null) {
        final posted = await service.showAppNotification(
          title: _title,
          body: _body,
          key: _key,
          action: biometricLoginNudgeAction,
        );
        if (!posted) return;
        nextDue = now.add(_interval);
      }
      // A due date in the past was the scheduled reminder firing.
      while (!nextDue!.isAfter(now)) {
        nextDue = nextDue.add(_interval);
      }
      await _prefs.setInt(_nextDueKey, nextDue.millisecondsSinceEpoch);
      await service.cancelReminder(_reminderId);
      await service.scheduleReminder(
        id: _reminderId,
        title: _title,
        body: _body,
        dueAt: nextDue,
        action: biometricLoginNudgeAction,
        argument: '',
      );
    } catch (_) {
      // A missed suggestion is not worth surfacing.
    }
  }

  DateTime? _nextDue() {
    final millis = _prefs.getInt(_nextDueKey);
    return millis == null ? null : DateTime.fromMillisecondsSinceEpoch(millis);
  }
}
