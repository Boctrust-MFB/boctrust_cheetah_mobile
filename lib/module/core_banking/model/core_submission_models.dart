import 'package:equatable/equatable.dart';

import '../../../app/services.dart';
import 'core_transfer_requery_models.dart';

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

/// What an acknowledgement says happened to the money.
enum CoreAckOutcome { succeeded, failed, processing, unknown }

/// The body Core returns when it accepts a transfer. Acceptance is not
/// completion.
class CoreTransferAck extends Equatable {
  const CoreTransferAck({
    this.responseCode,
    this.reference,
    this.message,
    this.status,
    this.uniqueIdentifier,
    this.retrievalReference,
    this.transactionReference,
  });

  factory CoreTransferAck.fromJson(Object? json) {
    if (json is! Map) throw const FormatException('Invalid transfer reply.');
    return CoreTransferAck(
      responseCode: _text(json['responseCode']),
      reference: _text(json['reference']),
      message: _text(json['message']),
      status: _text(json['status']),
      uniqueIdentifier: _text(json['uniqueIdentifier']),
      retrievalReference: _text(json['retrievalReference']),
      transactionReference: _text(json['transactionReference']),
    );
  }

  final String? responseCode;
  final String? reference;
  final String? message;
  final String? status;
  final String? uniqueIdentifier;

  /// Intrabank re-query identifier. Not a receipt reference.
  final String? retrievalReference;

  /// Interbank re-query identifier. Not a receipt reference.
  final String? transactionReference;

  /// The identifier [kind]'s live re-query takes, or null when Core did not
  /// return one. Receipt references are never substituted.
  CoreTrackingReference? trackingReference(CoreTransferKind kind) {
    final value = switch (kind) {
      CoreTransferKind.intrabank => retrievalReference,
      CoreTransferKind.interbank => transactionReference,
    };
    return value == null ? null : CoreTrackingReference(kind, value);
  }

  /// The outcome this acknowledgement shows, by the same allowlist as a live
  /// status query.
  ///
  /// [codeConfirmsCompletion] is true only for an endpoint whose `00` is
  /// recorded as final (bill payments). Otherwise success is shown as
  /// processing until a live query confirms it. An accepted reply with no
  /// status is processing; an unfamiliar or contradictory one is unknown.
  CoreAckOutcome outcomeFor({required bool codeConfirmsCompletion}) {
    final state = classifyProviderStatus(
      status: status,
      responseCode: responseCode,
    );
    return switch (state) {
      CoreLiveState.completed =>
        codeConfirmsCompletion
            ? CoreAckOutcome.succeeded
            : CoreAckOutcome.processing,
      CoreLiveState.failed => CoreAckOutcome.failed,
      CoreLiveState.pending => CoreAckOutcome.processing,
      CoreLiveState.reversed || CoreLiveState.unknown when status == null =>
        codeConfirmsCompletion && responseCode == '00'
            ? CoreAckOutcome.succeeded
            : CoreAckOutcome.processing,
      CoreLiveState.reversed || CoreLiveState.unknown => CoreAckOutcome.unknown,
    };
  }

  /// BankOne's own explanation as a sentence, e.g. "Exceeds Cash Limit.",
  /// shown with a failure.
  String? get reason {
    final text = message;
    if (text == null) return null;
    return RegExp(r'[.!?]$').hasMatch(text) ? text : '$text.';
  }

  /// The reference to quote to support: Core's reference, or BankOne's
  /// unique identifier when the reference comes back empty.
  String? get displayReference => reference ?? uniqueIdentifier;

  @override
  List<Object?> get props => [
    responseCode,
    reference,
    message,
    status,
    uniqueIdentifier,
    retrievalReference,
    transactionReference,
  ];
}

enum CoreRejection {
  validation('Please check the details and try again.'),
  insufficientFunds('Your balance is not enough for this amount.'),
  accountRestricted('Your account is restricted. Please contact support.'),
  accountMissing('This account is not available.'),
  billUnavailable("This provider or plan isn't available right now."),
  referenceCollision('Something went wrong. You can try again.'),
  wrongPin('That PIN is incorrect. Please try again.'),
  transferRestricted(
    'Transfers are restricted on this account, or it was locked after too '
    'many incorrect PIN attempts. Please contact support.',
  ),
  sessionExpired('Your session has expired. Please sign in again.'),
  bankDeclined('The bank declined this transfer.'),
  initiationFailed("We couldn't start this transfer."),
  checkRefused(
    "This transfer can't continue: it may have expired, or your account may "
    'be locked.',
  ),
  checksInconsistent("We couldn't confirm this transfer's security checks."),
  checkInterrupted("We couldn't complete the security check."),
  initiationExpired('This transfer timed out before it was confirmed.'),
  checksUnsupported("This transfer needs a check the app can't do yet."),
  identityFailed(
    "We couldn't confirm your identity, so this transfer was not sent.",
  ),
  identityUnavailable(
    "The identity check isn't available right now. Please try again later.",
  ),
  identityProviderUnsupported(
    "This transfer needs an identity check the app can't do yet.",
  ),
  identityNotConfirmed(
    "This transfer couldn't be confirmed. It may have expired or your account may be restricted. Please start it again.",
  ),

  /// Boc Flex is frozen or its status could not be confirmed; nothing was
  /// sent.
  sourcePaused('Transfers paused while Boc Flex is frozen'),
  billSourcePaused('Payments paused while Boc Flex is frozen'),
  sourceUnconfirmed('We could not confirm your Boc Flex status. Try again.'),

  /// Switched off by the security policy before this step was sent.
  featureUnavailable("This transfer isn't available right now."),
  other('This request was declined.');

  const CoreRejection(this.message);

  /// Customer-safe copy; server messages are not shown verbatim.
  final String message;
}

/// What happened to a money-moving request.
sealed class CoreSubmissionOutcome extends Equatable {
  const CoreSubmissionOutcome();
}

/// Core accepted the request. Completion is only ever shown from an
/// authoritative status (interbank) or a documented success code.
final class AcceptedSubmission extends CoreSubmissionOutcome {
  const AcceptedSubmission(this.ack);
  final CoreTransferAck ack;

  @override
  List<Object?> get props => [ack];
}

/// Core declined the request; no money moved.
final class RejectedSubmission extends CoreSubmissionOutcome {
  const RejectedSubmission(this.reason, {this.detail});
  final CoreRejection reason;

  /// Core's own reason, shown when the Swagger documents it as the
  /// customer-facing explanation (a bank decline).
  final String? detail;
  String get message => detail ?? reason.message;

  @override
  List<Object?> get props => [reason, detail];
}

/// No reliable answer. The money may or may not have moved, so this is never
/// shown as success or failure and is never resent automatically.
final class UnknownSubmission extends CoreSubmissionOutcome {
  const UnknownSubmission();
  String get message =>
      "We couldn't confirm this transaction. Check your balance before "
      'trying again.';

  @override
  List<Object?> get props => [];
}

/// Classifies a money-moving response.
CoreSubmissionOutcome mapCoreSubmission(
  ServiceResponse<CoreTransferAck> response,
) {
  final ack = response.data;
  if (response.status == ServiceStatus.success && ack != null) {
    return AcceptedSubmission(ack);
  }
  // Never sent (Core not configured), so nothing can have moved.
  if (response.status == ServiceStatus.blocked) {
    return const RejectedSubmission(CoreRejection.other);
  }
  final code = response.statusCode;
  return switch (code) {
    400 => RejectedSubmission(
      (response.message ?? '').toLowerCase().contains('insufficient')
          ? CoreRejection.insufficientFunds
          : CoreRejection.validation,
    ),
    403 => const RejectedSubmission(CoreRejection.accountRestricted),
    404 => const RejectedSubmission(CoreRejection.accountMissing),
    409 => const RejectedSubmission(CoreRejection.referenceCollision),
    final int c when c >= 400 && c < 500 => const RejectedSubmission(
      CoreRejection.other,
    ),
    // No status, a server fault, or a 2xx that could not be read.
    _ => const UnknownSubmission(),
  };
}

/// Classifies a transfer finalize reply by the Swagger: 403 is a restricted,
/// locked or expired initiation and 422 a bank decline (its message is the
/// reason) — neither moved money. A 409 may mean the transfer is already
/// being processed, and a 500 that BankOne could not be reached, so both are
/// unknown: never "nothing moved", never retried. A 401 the client produced
/// for an expired session was never sent.
CoreSubmissionOutcome mapCoreTransferSubmission(
  ServiceResponse<CoreTransferAck> response,
) {
  if (response.status == ServiceStatus.success) {
    return mapCoreSubmission(response);
  }
  return switch (response.statusCode) {
    401 => const RejectedSubmission(CoreRejection.sessionExpired),
    403 => const RejectedSubmission(CoreRejection.transferRestricted),
    409 => const UnknownSubmission(),
    422 => RejectedSubmission(
      CoreRejection.bankDeclined,
      detail: response.message?.trim().isNotEmpty ?? false
          ? response.message!.trim()
          : null,
    ),
    _ => mapCoreSubmission(response),
  };
}

/// Classifies a bill payment reply: a 400 carries Core's own message (the
/// reason the payment was refused), a 404 means the provider or plan is gone.
/// Everything else follows [mapCoreSubmission].
CoreSubmissionOutcome mapCoreBillSubmission(
  ServiceResponse<CoreTransferAck> response,
) {
  if (response.status == ServiceStatus.success) {
    return mapCoreSubmission(response);
  }
  final message = response.message?.trim();
  return switch (response.statusCode) {
    400 when !(message ?? '').toLowerCase().contains('insufficient') =>
      RejectedSubmission(
        CoreRejection.validation,
        detail: message?.isNotEmpty ?? false ? message : null,
      ),
    404 => const RejectedSubmission(CoreRejection.billUnavailable),
    _ => mapCoreSubmission(response),
  };
}
