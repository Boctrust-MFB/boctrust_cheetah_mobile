import 'package:equatable/equatable.dart';

import '../../../utils/auth_input.dart';
import 'auth_enums.dart';
import 'remembered_biometric_profile.dart';

/// Non-secret data for the account remembered on this device's Login page.
///
/// Holds only what identifies the account and greets the customer; never a
/// password, token, or full profile.
class RememberedLoginProfile extends Equatable {
  const RememberedLoginProfile({
    this.schemaVersion = currentSchemaVersion,
    required this.userId,
    required this.identifier,
    required this.identifierType,
    required this.firstName,
  });

  static const currentSchemaVersion = 1;

  /// Copies the identity out of a biometric profile, for the upgrade path.
  factory RememberedLoginProfile.fromBiometric(
    RememberedBiometricProfile profile,
  ) => RememberedLoginProfile(
    userId: profile.userId,
    identifier: profile.identifier,
    identifierType: profile.identifierType,
    firstName: profile.firstName,
  );

  /// Throws [FormatException] for any malformed, unsupported, or inconsistent
  /// value rather than accepting it.
  factory RememberedLoginProfile.fromJson(Map<String, Object?> json) {
    if (json['schemaVersion'] != currentSchemaVersion) {
      throw const FormatException('Unsupported login profile schema.');
    }
    final profile = RememberedLoginProfile(
      userId: _string(json['userId']).trim(),
      identifier: normalizeIdentifier(_string(json['identifier'])),
      identifierType: IdentifierType.fromWire(json['identifierType']),
      firstName: _string(json['firstName']).trim(),
    );
    if (!profile.isValid) {
      throw const FormatException('Invalid login profile.');
    }
    return profile;
  }

  final int schemaVersion;
  final String userId;
  final String identifier;
  final IdentifierType identifierType;
  final String firstName;

  bool get isValid =>
      schemaVersion == currentSchemaVersion &&
      userId.trim().isNotEmpty &&
      firstName.trim().isNotEmpty &&
      identifierType != IdentifierType.unknown &&
      identifierTypeFor(identifier) == identifierType &&
      isValidIdentifier(identifier, identifierType);

  Map<String, Object?> toJson() => {
    'schemaVersion': schemaVersion,
    'userId': userId,
    'identifier': identifier,
    'identifierType': identifierType.wireValue,
    'firstName': firstName,
  };

  static String _string(Object? value) {
    if (value is! String) {
      throw const FormatException('Invalid login profile field.');
    }
    return value;
  }

  @override
  List<Object?> get props => [
    schemaVersion,
    userId,
    identifier,
    identifierType,
    firstName,
  ];
}
