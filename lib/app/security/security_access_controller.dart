import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../module/account/model/user_profile_model.dart';
import '../../module/onboarding/provider/auth_session_provider.dart';
import '../../module/onboarding/provider/security_action_providers.dart';
import '../bootstrap_provider.dart';
import '../firebase_remote_config_service.dart';
import '../preferences.dart';
import 'security_catalog.dart';
import 'security_identity.dart';
import 'security_policy.dart';

/// Activated values older than this, with no successful fetch since, are
/// not trusted: protected content waits behind the security shell.
/// Shown when a flow's own permission refuses a request before it is sent.
const securityDeniedMessage = "This feature isn't available right now.";

const securityPolicyMaxAge = Duration(hours: 12);

/// Highest policy version this install has activated. A lower one is never
/// accepted afterwards, so a stale cache cannot reopen access.
const _highestPolicyVersionKey = 'security.highest_policy_version';

/// Remote Config parameters holding the restriction lists' resolved values.
const securityRestrictedGlobalKey = 'sec_restricted_global';
const securityRestrictedMoneyMovementKey = 'sec_restricted_money_movement';

String securityRestrictedKeyFor(String permission) =>
    'sec_restricted__${permission.replaceAll('.', '_')}';
String securityPilotKeyFor(String permission) =>
    'sec_pilot__${permission.replaceAll('.', '_')}';

enum SecurityPhase {
  /// No usable policy yet: only the security shell shows.
  booting,

  /// A usable policy is active.
  ready,

  /// The app is locked, the policy is unusable, or the signed-in subject is
  /// globally restricted.
  blocked,
}

class SecurityAccessState {
  const SecurityAccessState({
    required this.phase,
    this.policy = SecurityPolicy.closed,
    this.restrictions = SubjectRestrictions.none,
    this.subjectUserId,
    this.blockReason,
  });

  final SecurityPhase phase;
  final SecurityPolicy policy;
  final SubjectRestrictions restrictions;

  /// The user whose restrictions are resolved, or null before sign-in.
  final String? subjectUserId;

  /// Why the app is blocked: [AccessReason.appLocked],
  /// [AccessReason.userRestricted], or null when the policy is unusable.
  final AccessReason? blockReason;

  AccessReason decide(String permission) {
    if (phase != SecurityPhase.ready) return AccessReason.appLocked;
    return evaluateAccess(permission, policy, restrictions);
  }

  bool allows(String permission) => decide(permission).isAllowed;

  SecurityAccessState copyWith({
    SecurityPhase? phase,
    SecurityPolicy? policy,
    SubjectRestrictions? restrictions,
    String? subjectUserId,
    bool clearSubject = false,
    AccessReason? blockReason,
    bool clearBlockReason = false,
  }) => SecurityAccessState(
    phase: phase ?? this.phase,
    policy: policy ?? this.policy,
    restrictions: restrictions ?? this.restrictions,
    subjectUserId: clearSubject ? null : (subjectUserId ?? this.subjectUserId),
    blockReason: clearBlockReason ? null : (blockReason ?? this.blockReason),
  );
}

final securityAccessProvider =
    NotifierProvider<SecurityAccessController, SecurityAccessState>(
      SecurityAccessController.new,
    );

/// Whether [permission] is currently allowed. Rebuilds when the policy,
/// the restrictions or the phase change.
final securityPermissionProvider = Provider.family<bool, String>(
  (ref, permission) => ref.watch(securityAccessProvider).allows(permission),
);

/// Holds the Remote Config security policy and the signed-in subject's
/// restrictions, and decides every permission. App-side only: the User and
/// Core APIs check nothing in this phase.
class SecurityAccessController extends Notifier<SecurityAccessState> {
  StreamSubscription<void>? _updates;
  Future<void>? _starting;
  bool _signingOut = false;

  @override
  SecurityAccessState build() {
    ref.onDispose(() => _updates?.cancel());
    return const SecurityAccessState(phase: SecurityPhase.booting);
  }

  FirebaseRemoteConfigService get _remote =>
      ref.read(firebaseRemoteConfigServiceProvider);

  /// Cold start: clears any signals a previous process left, fetches the
  /// anonymous policy and starts listening for real-time updates.
  Future<void> start() => _starting ??= _start();

  Future<void> _start() async {
    _updates ??= _remote.updates.listen((_) => unawaited(_reevaluate()));
    await _setSignals(clearedSecuritySignals);
    await refresh();
  }

  /// Fetches (normal interval) and re-evaluates. Used on resume and by the
  /// blocked screen's Retry.
  Future<void> refresh({bool force = false}) async {
    final fetched = await _remote.fetchAndActivate(force: force);
    await _reevaluate(fetchedNow: fetched);
  }

  /// After sign-in: sets the verified profile's signals and forces a fetch,
  /// so the backend resolves this subject's lists. False when the fetch
  /// failed: no private route may open until a retry succeeds.
  Future<bool> resolveSubject(UserOwnProfileData profile) async {
    final signalsSet = await _setSignals(
      securitySignalsFor(
        userId: profile.userId,
        email: profile.email,
        phone: profile.phoneNumber,
      ),
    );
    if (!signalsSet) return false;
    final fetched = await _remote.fetchAndActivate(force: true);
    if (!fetched) return false;
    state = state.copyWith(subjectUserId: profile.userId);
    await _reevaluate(fetchedNow: true);
    return state.phase == SecurityPhase.ready;
  }

  /// Sign-out, session expiry and account switch: forget the subject.
  void clearSubject() {
    if (state.subjectUserId == null &&
        identical(state.restrictions, SubjectRestrictions.none)) {
      return;
    }
    state = state.copyWith(
      clearSubject: true,
      restrictions: SubjectRestrictions.none,
    );
    unawaited(_setSignals(clearedSecuritySignals));
  }

  /// The blocked screen's Retry or Continue: a restriction block is lifted
  /// back to sign-in; a lockdown is lifted only by a fresh policy.
  Future<void> retry() async {
    if (state.blockReason == AccessReason.userRestricted) {
      state = state.copyWith(
        phase: SecurityPhase.booting,
        clearBlockReason: true,
      );
    }
    await refresh(force: true);
  }

  Future<bool> _setSignals(Map<String, Object?> signals) async {
    try {
      final config = await _remote.config();
      await config.setCustomSignals(signals);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _reevaluate({bool fetchedNow = false}) async {
    SecurityPolicy policy;
    SubjectRestrictions restrictions;
    try {
      final config = await _remote.config();
      // A negative age means the clock was set back past the last fetch:
      // treat it as stale so an old allow cannot be revived.
      final age = DateTime.now().difference(config.lastFetchTime);
      final fresh =
          fetchedNow || (!age.isNegative && age < securityPolicyMaxAge);
      policy = fresh
          ? _acceptVersion(
              SecurityPolicy.parse(
                _decode(config.getString(RemoteConfigKeys.securityPolicy)),
              ),
            )
          : SecurityPolicy.closed;
      restrictions = state.subjectUserId == null
          ? SubjectRestrictions.none
          : SubjectRestrictions(
              global: config.getBool(securityRestrictedGlobalKey),
              moneyMovement: config.getBool(securityRestrictedMoneyMovementKey),
              features: {
                for (final id in securityPermissionIds)
                  if (config.getBool(securityRestrictedKeyFor(id))) id,
              },
              pilots: {
                for (final id in securityPermissionIds)
                  if (config.getBool(securityPilotKeyFor(id))) id,
              },
            );
    } catch (_) {
      policy = SecurityPolicy.closed;
      restrictions = SubjectRestrictions.none;
    }

    if (policy.isClosed || !policy.appEnabled) {
      state = state.copyWith(
        phase: SecurityPhase.blocked,
        policy: policy,
        restrictions: restrictions,
        blockReason: policy.isClosed ? null : AccessReason.appLocked,
        clearBlockReason: policy.isClosed,
      );
      await _signOut();
      return;
    }
    if (restrictions.global) {
      state = state.copyWith(
        phase: SecurityPhase.blocked,
        policy: policy,
        restrictions: restrictions,
        blockReason: AccessReason.userRestricted,
      );
      await _signOut();
      return;
    }
    // A restriction block stays until the customer leaves it.
    if (state.blockReason == AccessReason.userRestricted) {
      state = state.copyWith(policy: policy, restrictions: restrictions);
      return;
    }
    state = state.copyWith(
      phase: SecurityPhase.ready,
      policy: policy,
      restrictions: restrictions,
      clearBlockReason: true,
    );
  }

  /// Rejects a version lower than one already activated on this install.
  SecurityPolicy _acceptVersion(SecurityPolicy policy) {
    if (policy.isClosed) return policy;
    final preferences = ref.read(sharedPreferencesProvider);
    final highest = preferences.getInt(_highestPolicyVersionKey) ?? 0;
    if (policy.policyVersion < highest) return SecurityPolicy.closed;
    if (policy.policyVersion > highest) {
      unawaited(
        preferences.setInt(_highestPolicyVersionKey, policy.policyVersion),
      );
    }
    return policy;
  }

  /// Clears the session and private state, revoking the server session in
  /// the background, and resets the startup gate so the app starts cleanly
  /// once access returns.
  Future<void> _signOut() async {
    if (_signingOut) return;
    _signingOut = true;
    try {
      if (ref.read(authSessionProvider) != null) {
        await ref.read(logoutProvider.notifier).logout();
      }
      ref.invalidate(startupGateProvider);
    } catch (_) {
      // The blocked screen still covers every route.
    } finally {
      _signingOut = false;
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
