import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Custom signal keys the Remote Config restriction conditions match on.
const securityUidSignal = 'sec_uid';
const securityEmailSignal = 'sec_email';
const securityPhoneSignal = 'sec_phone';

/// Fixed prefix for the identity hashes. It is not a secret: it only keeps
/// the hashes from matching generic unsalted lookup tables. Changing it
/// invalidates every list.
const _identityHashPrefix = 'boctrust-rc-v1';

/// Trimmed and lowercased, or null when it is not an email.
String? normalizeSecurityEmail(String? email) {
  final value = email?.trim().toLowerCase();
  if (value == null || !value.contains('@') || value.length < 3) return null;
  return value;
}

/// E.164 for a Nigerian number, or the digits with a leading `+` for an
/// international one; null when there are too few digits to be a phone.
/// `08012345678`, `2348012345678` and `+234 801 234 5678` all give
/// `+2348012345678`.
String? normalizeSecurityPhone(String? phone) {
  if (phone == null) return null;
  final trimmed = phone.trim();
  final digits = trimmed.replaceAll(RegExp(r'\D'), '');
  if (digits.length < 10) return null;
  if (trimmed.startsWith('+')) return '+$digits';
  if (digits.length == 11 && digits.startsWith('0')) {
    return '+234${digits.substring(1)}';
  }
  if (digits.length == 13 && digits.startsWith('234')) return '+$digits';
  if (digits.length == 10) return '+234$digits';
  return '+$digits';
}

/// Lowercase hex SHA-256 of `boctrust-rc-v1|<kind>|<normalized value>`.
/// `tool/restriction_identity.dart` prints the same value for operators.
String securityIdentityHash(String kind, String normalizedValue) => sha256
    .convert(utf8.encode('$_identityHashPrefix|$kind|$normalizedValue'))
    .toString();

/// The three custom signals for a verified profile. A field the profile
/// lacks is sent as null, which removes that signal.
Map<String, Object?> securitySignalsFor({
  required String userId,
  required String? email,
  required String? phone,
}) {
  final normalizedEmail = normalizeSecurityEmail(email);
  final normalizedPhone = normalizeSecurityPhone(phone);
  return {
    securityUidSignal: userId.trim().isEmpty ? null : userId.trim(),
    securityEmailSignal: normalizedEmail == null
        ? null
        : securityIdentityHash('email', normalizedEmail),
    securityPhoneSignal: normalizedPhone == null
        ? null
        : securityIdentityHash('phone', normalizedPhone),
  };
}

/// Removes every signal, so the next fetch resolves no restriction.
const clearedSecuritySignals = <String, Object?>{
  securityUidSignal: null,
  securityEmailSignal: null,
  securityPhoneSignal: null,
};
