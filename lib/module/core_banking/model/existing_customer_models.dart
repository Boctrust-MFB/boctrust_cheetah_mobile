import 'package:equatable/equatable.dart';

import 'core_json.dart';
import 'customer_bank_account_models.dart';

/// `status` of an `ExistingCustomerResult`.
enum ExistingCustomerStatus {
  newCustomer('new_customer'),
  visitBranch('visit_branch'),
  confirmAccounts('confirm_accounts'),
  otpRequired('otp_required'),
  linked('linked'),
  unmatched('unmatched'),
  alreadyOnboarded('already_onboarded');

  const ExistingCustomerStatus(this.wireValue);
  final String wireValue;

  static ExistingCustomerStatus? parse(Object? value) {
    for (final status in values) {
      if (status.wireValue == value) return status;
    }
    return null;
  }
}

/// A masked account shown before the customer confirms it is theirs.
class ExistingAccountPreview extends Equatable {
  const ExistingAccountPreview({
    required this.productName,
    required this.maskedAccountNumber,
    this.status,
  });

  final String productName;
  final String maskedAccountNumber;
  final String? status;

  static ExistingAccountPreview? tryParse(Object? json) {
    if (json is! Map) return null;
    final name = coreText(json['productName']);
    final number = coreText(json['maskedAccountNumber']);
    if (name == null || number == null) return null;
    return ExistingAccountPreview(
      productName: name,
      maskedAccountNumber: number,
      status: coreText(json['status']),
    );
  }

  @override
  List<Object?> get props => [productName, maskedAccountNumber, status];
}

/// `data` of the `/me/existing-customer/*` replies.
class ExistingCustomerResult extends Equatable {
  const ExistingCustomerResult({
    required this.status,
    this.accounts = const [],
    this.otpChannel,
    this.otpDestination,
    this.otpExpiresIn,
    this.flexAccountNumber,
  });

  final ExistingCustomerStatus status;
  final List<ExistingAccountPreview> accounts;

  /// `sms` or `email`, when Core says which.
  final String? otpChannel;

  /// Already masked by Core.
  final String? otpDestination;
  final Duration? otpExpiresIn;

  /// The BocFlex number from `bankAccounts` of a `linked` reply, or null.
  final String? flexAccountNumber;

  /// Null for an unknown `status`, `confirm_accounts` without a list of
  /// accounts, or `otp_required` without a destination. Callers treat null
  /// as uncertain, never as a new customer.
  static ExistingCustomerResult? tryParse(Object? json) {
    if (json is! Map) return null;
    final status = ExistingCustomerStatus.parse(json['status']);
    if (status == null) return null;

    final rawAccounts = json['accounts'];
    if (status == ExistingCustomerStatus.confirmAccounts &&
        rawAccounts is! List) {
      return null;
    }
    final destination = coreText(json['otpDestination']);
    if (status == ExistingCustomerStatus.otpRequired && destination == null) {
      return null;
    }

    final seconds = json['otpExpiresInSeconds'];
    return ExistingCustomerResult(
      status: status,
      accounts: List.unmodifiable(
        (rawAccounts is List ? rawAccounts : const [])
            .map(ExistingAccountPreview.tryParse)
            .whereType<ExistingAccountPreview>(),
      ),
      otpChannel: coreText(json['otpChannel']),
      otpDestination: destination,
      otpExpiresIn: seconds is int && seconds > 0
          ? Duration(seconds: seconds)
          : null,
      flexAccountNumber: status == ExistingCustomerStatus.linked
          ? _flexNumber(json['bankAccounts'])
          : null,
    );
  }

  /// The BocFlex item that was created or already existed, if any.
  static String? _flexNumber(Object? rows) {
    if (rows is! List) return null;
    for (final row in rows) {
      if (row is! Map) continue;
      if (row['productCode'] != kFlexProductCode) continue;
      final state = row['status'];
      if (state != 'created' && state != 'already_exists') continue;
      final number = coreText(row['accountNumber']);
      if (number != null) return number;
    }
    return null;
  }

  @override
  List<Object?> get props => [
    status,
    accounts,
    otpChannel,
    otpDestination,
    otpExpiresIn,
    flexAccountNumber,
  ];
}

/// What happened to one existing-customer call.
sealed class ExistingCustomerOutcome extends Equatable {
  const ExistingCustomerOutcome();

  @override
  List<Object?> get props => const [];
}

/// Core answered with a reply the app understands.
final class ExistingCustomerReply extends ExistingCustomerOutcome {
  const ExistingCustomerReply(this.result);
  final ExistingCustomerResult result;

  @override
  List<Object?> get props => [result];
}

/// `400` on `otp/verify`: the code is wrong or expired.
final class ExistingCustomerWrongCode extends ExistingCustomerOutcome {
  const ExistingCustomerWrongCode();
}

/// `409`: the server-side step is gone; restart from `lookup`. On `resend`
/// it means a code is already pending or was sent within 60 seconds.
final class ExistingCustomerConflict extends ExistingCustomerOutcome {
  const ExistingCustomerConflict();
}

/// `400` on `lookup`: no verified BVN.
final class ExistingCustomerNoBvn extends ExistingCustomerOutcome {
  const ExistingCustomerNoBvn();
}

/// A timeout, `5xx`, unknown status, an unreadable `200`, or a request that
/// was never sent. Never read as a new customer.
final class ExistingCustomerUncertain extends ExistingCustomerOutcome {
  const ExistingCustomerUncertain();
}
