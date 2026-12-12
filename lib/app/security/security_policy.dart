import 'security_catalog.dart';

/// A feature's status in the policy.
enum FeatureStatus {
  /// On for everyone not on a restriction list.
  live,

  /// On only for subjects on the feature's pilot list.
  pilot,

  /// Built, switched off on purpose.
  off,

  /// No contract in this build; the flag cannot enable it.
  unavailable,

  /// The teaser page only.
  comingSoon;

  static FeatureStatus? tryParse(Object? value) => switch (value) {
    'live' => live,
    'pilot' => pilot,
    'off' => off,
    'unavailable' => unavailable,
    'comingSoon' => comingSoon,
    _ => null,
  };
}

/// The decoded `app_security_policy_v1` parameter.
class SecurityPolicy {
  const SecurityPolicy({
    required this.policyVersion,
    required this.appEnabled,
    required this.moneyMovementEnabled,
    required this.features,
    this.lockdownMessageCode,
  });

  /// Denies everything. Used for the in-app default and for any value that
  /// fails validation.
  static const closed = SecurityPolicy(
    policyVersion: 0,
    appEnabled: false,
    moneyMovementEnabled: false,
    features: {},
  );

  static const supportedSchemaVersion = 1;

  final int policyVersion;
  final bool appEnabled;
  final bool moneyMovementEnabled;
  final Map<String, FeatureStatus> features;

  /// A non-sensitive code the blocked screen may show. Never free text.
  final String? lockdownMessageCode;

  bool get isClosed => identical(this, closed);

  /// Parses [json] strictly: an unknown schema, a missing key, a wrong type
  /// or an unknown status gives [closed] rather than a partial policy.
  /// Feature IDs this build does not know are ignored.
  static SecurityPolicy parse(Object? json) {
    if (json is! Map) return closed;
    final schema = json['schemaVersion'];
    final version = json['policyVersion'];
    final appEnabled = json['appEnabled'];
    final moneyMovement = json['moneyMovementEnabled'];
    final features = json['features'];
    final messageCode = json['lockdownMessageCode'];
    if (schema != supportedSchemaVersion ||
        version is! int ||
        version < 1 ||
        appEnabled is! bool ||
        moneyMovement is! bool ||
        features is! Map ||
        (messageCode != null && messageCode is! String)) {
      return closed;
    }
    final parsed = <String, FeatureStatus>{};
    for (final MapEntry(:key, :value) in features.entries) {
      final status = FeatureStatus.tryParse(value);
      if (key is! String || status == null) return closed;
      if (securityPermissionIds.contains(key)) parsed[key] = status;
    }
    return SecurityPolicy(
      policyVersion: version,
      appEnabled: appEnabled,
      moneyMovementEnabled: moneyMovement,
      features: Map.unmodifiable(parsed),
      lockdownMessageCode: messageCode as String?,
    );
  }
}

/// The restriction booleans Remote Config resolved for the signed-in
/// subject. Before sign-in, and after sign-out, nothing is restricted.
class SubjectRestrictions {
  const SubjectRestrictions({
    this.global = false,
    this.moneyMovement = false,
    this.features = const {},
    this.pilots = const {},
  });

  static const none = SubjectRestrictions();

  final bool global;
  final bool moneyMovement;

  /// Permission IDs this subject is restricted from.
  final Set<String> features;

  /// Permission IDs this subject may use while they are in pilot.
  final Set<String> pilots;
}

/// Why access was allowed or denied. Codes only; never shown as free text.
enum AccessReason {
  allowed,
  appLocked,
  userRestricted,
  moneyMovementOff,
  parentDenied,
  featureDisabled,
  featureRestricted,
  pilotOnly,
}

extension AccessReasonX on AccessReason {
  bool get isAllowed => this == AccessReason.allowed;
}

/// Applies the policy's precedence to [permission]; the first rule that
/// matches wins.
AccessReason evaluateAccess(
  String permission,
  SecurityPolicy policy,
  SubjectRestrictions restrictions,
) {
  if (!policy.appEnabled) return AccessReason.appLocked;
  if (restrictions.global) return AccessReason.userRestricted;
  if (debitPermissionIds.contains(permission) &&
      (!policy.moneyMovementEnabled || restrictions.moneyMovement)) {
    return AccessReason.moneyMovementOff;
  }
  for (final parent in securityParentsOf(permission)) {
    if (!_ownAccess(parent, policy, restrictions).isAllowed) {
      return AccessReason.parentDenied;
    }
  }
  return _ownAccess(permission, policy, restrictions);
}

AccessReason _ownAccess(
  String permission,
  SecurityPolicy policy,
  SubjectRestrictions restrictions,
) {
  final status = policy.features[permission];
  final teaser =
      status == FeatureStatus.comingSoon &&
      securityTeaserPermissionIds.contains(permission);
  if (status != FeatureStatus.live &&
      status != FeatureStatus.pilot &&
      !teaser) {
    return AccessReason.featureDisabled;
  }
  if (restrictions.features.contains(permission)) {
    return AccessReason.featureRestricted;
  }
  if (status == FeatureStatus.pilot &&
      !restrictions.pilots.contains(permission)) {
    return AccessReason.pilotOnly;
  }
  return AccessReason.allowed;
}
