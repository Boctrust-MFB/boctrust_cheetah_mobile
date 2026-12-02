import 'package:flutter/foundation.dart';

enum AppMessageTone { info, success, error }

@immutable
class AppRouteArguments {
  const AppRouteArguments({
    this.message,
    this.messageTone = AppMessageTone.info,
    this.entityId,
    this.bankCode,
    this.accountName,
  });

  final String? message;
  final AppMessageTone messageTone;
  final String? entityId;
  final String? bankCode;

  /// The recipient's name as name enquiry just returned it, so a transfer
  /// can open on its amount step without looking the account up again.
  final String? accountName;
}
