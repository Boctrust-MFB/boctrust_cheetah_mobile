// Prints the normalized value and the Remote Config hash for a customer's
// email or phone, for pasting into a restriction-list condition.
//
//   dart run tool/restriction_identity.dart someone@example.com
//   dart run tool/restriction_identity.dart 08012345678
//
// The hash is the same one the app sends as `sec_email` or `sec_phone`.
// Never paste raw emails or phones into Remote Config.
import 'dart:io';

import 'package:boctrust_savings_loan/app/security/security_identity.dart';

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln(
      'Usage: dart run tool/restriction_identity.dart <email|phone>',
    );
    exitCode = 64;
    return;
  }
  final input = args.single;
  final email = normalizeSecurityEmail(input);
  final phone = email == null ? normalizeSecurityPhone(input) : null;
  if (email == null && phone == null) {
    stderr.writeln('Not an email or a phone number.');
    exitCode = 65;
    return;
  }
  final kind = email != null ? 'email' : 'phone';
  final value = email ?? phone!;
  stdout
    ..writeln(
      'signal:     ${kind == 'email' ? securityEmailSignal : securityPhoneSignal}',
    )
    ..writeln('normalized: $value')
    ..writeln('hash:       ${securityIdentityHash(kind, value)}');
}
