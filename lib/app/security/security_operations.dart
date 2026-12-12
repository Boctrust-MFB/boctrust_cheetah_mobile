import 'package:dio/dio.dart';

import '../api_endpoints.dart';
import '../core_api_endpoints.dart';
import '../error_reporting.dart' show ApiBackend;

/// One API operation and the permissions that may use it. Several callers
/// share some endpoints (bank lookup serves transfers and scan to pay), so
/// any one allowed permission admits the operation ([anyOf]). A system
/// operation needs no permission and stays open even during a lockdown.
class SecurityOperation {
  const SecurityOperation(this.backend, this.method, this.template, this.anyOf)
    : system = false;

  const SecurityOperation.system(this.backend, this.method, this.template)
    : anyOf = const {},
      system = true;

  final ApiBackend backend;
  final String method;
  final String template;
  final Set<String> anyOf;
  final bool system;
}

const _intrabankSenders = {
  'transfers.boctrust',
  'transfers.ownAccount',
  'transfers.beneficiary',
  'transfers.scanToPay',
};
const _interbankSenders = {
  'transfers.interbank',
  'transfers.beneficiary',
  'transfers.scanToPay',
};
const _anyTransfer = {
  'transfers.boctrust',
  'transfers.ownAccount',
  'transfers.beneficiary',
  'transfers.scanToPay',
  'transfers.interbank',
};
const _billPayers = {
  'payments.airtime',
  'payments.data',
  'payments.bills.electricity',
  'payments.bills.cable',
  'payments.bills.other',
  'payments.bills.water',
  'payments.bills.internet',
  'payments.bills.education',
};

const _u = ApiBackend.user;
const _c = ApiBackend.core;

/// Every API operation the app may send. A request matching none of these
/// is refused before it leaves the device.
const securityOperations = <SecurityOperation>[
  // System: sign-out revocation, push registration, and the profile read
  // that supplies the restriction signals.
  SecurityOperation.system(_u, 'POST', ApiEndpoints.logout),
  SecurityOperation.system(_u, 'PATCH', ApiEndpoints.fcmToken),
  SecurityOperation.system(_u, 'GET', ApiEndpoints.ownProfile),

  // Entry and authentication.
  SecurityOperation(_u, 'POST', ApiEndpoints.signup, {'auth.signup'}),
  // Shared by signup resend and new-device login; each flow also checks its
  // own permission before sending (see their notifiers).
  SecurityOperation(_u, 'POST', ApiEndpoints.requestOtp, {
    'auth.signup.otp',
    'auth.login.newDeviceOtp',
  }),
  SecurityOperation(_u, 'POST', ApiEndpoints.verifyAccount, {
    'auth.signup.otp',
  }),
  SecurityOperation(_u, 'POST', ApiEndpoints.createFirstPassword, {
    'auth.signup.createPassword',
  }),
  SecurityOperation(_u, 'POST', ApiEndpoints.login, {'auth.login'}),
  SecurityOperation(_u, 'POST', ApiEndpoints.verifyDevice, {
    'auth.login.newDeviceOtp',
  }),
  SecurityOperation(_u, 'POST', ApiEndpoints.forgotPassword, {
    'auth.passwordRecovery',
  }),
  SecurityOperation(_u, 'POST', ApiEndpoints.verifyPasswordOtp, {
    'auth.passwordRecovery',
  }),
  SecurityOperation(_u, 'POST', ApiEndpoints.resetPassword, {
    'auth.passwordRecovery',
  }),
  SecurityOperation(_u, 'POST', ApiEndpoints.createFirstPin, {
    'auth.pin.createFirst',
  }),
  SecurityOperation(_u, 'POST', ApiEndpoints.forgotPin, {'auth.pinRecovery'}),
  SecurityOperation(_u, 'POST', ApiEndpoints.verifyPinOtp, {
    'auth.pinRecovery',
  }),
  SecurityOperation(_u, 'POST', ApiEndpoints.resetPin, {'auth.pinRecovery'}),
  SecurityOperation(_u, 'POST', ApiEndpoints.initiateIdentifierVerification, {
    'auth.signup',
    'account.profile.view',
  }),
  SecurityOperation(_u, 'POST', ApiEndpoints.verifyIdentifier, {
    'auth.signup',
    'account.profile.view',
  }),

  // Security settings.
  SecurityOperation(_u, 'POST', ApiEndpoints.changePassword, {
    'security.passwordChange',
  }),
  // Re-authentication before a sensitive change, shared by several flows.
  SecurityOperation(_u, 'POST', ApiEndpoints.verifyCurrentPassword, {
    'security.passwordChange',
    'security.biometricEnrollment',
    'auth.login.biometric',
  }),
  SecurityOperation(_u, 'POST', ApiEndpoints.changePin, {'security.pinChange'}),
  SecurityOperation(_u, 'POST', ApiEndpoints.verifyCurrentPin, {
    'security.pinChange',
    'security.biometricEnrollment',
    'transfers.biometricAuthorization',
    'account.delete',
  }),

  // Profile, home and notifications.
  SecurityOperation(_u, 'GET', ApiEndpoints.ownHome, {'home'}),
  SecurityOperation(_u, 'GET', ApiEndpoints.ownTier, {'kyc', 'home'}),
  SecurityOperation(_u, 'GET', ApiEndpoints.ownRestrictions, {
    'home',
    'account',
    'transfers',
  }),
  SecurityOperation(_u, 'GET', ApiEndpoints.profileImageSignedUrl, {
    'account.profile.photo',
  }),
  SecurityOperation(_u, 'GET', ApiEndpoints.notifications, {
    'notifications.inbox',
  }),
  SecurityOperation(_u, 'GET', ApiEndpoints.notificationsUnreadCount, {
    'notifications.inbox',
  }),
  SecurityOperation(_u, 'POST', ApiEndpoints.notificationsMarkAllRead, {
    'notifications.manage',
  }),
  SecurityOperation(_u, 'PATCH', ApiEndpoints.notificationReadTemplate, {
    'notifications.manage',
  }),
  SecurityOperation(_u, 'DELETE', ApiEndpoints.notificationTemplate, {
    'notifications.manage',
  }),

  // Linked banks.
  SecurityOperation(_u, 'GET', ApiEndpoints.banks, {
    'accounts.linkedBanks.manage',
  }),
  SecurityOperation(_u, 'GET', ApiEndpoints.withdrawalBankAccounts, {
    'accounts.linkedBanks.view',
  }),
  SecurityOperation(
    _u,
    'GET',
    '${ApiEndpoints.withdrawalBankAccounts}/{bankAccountId}',
    {'accounts.linkedBanks.view'},
  ),
  SecurityOperation(_u, 'POST', ApiEndpoints.withdrawalBankAccounts, {
    'accounts.linkedBanks.manage',
  }),
  SecurityOperation(_u, 'POST', ApiEndpoints.resolveWithdrawalBankAccount, {
    'accounts.linkedBanks.manage',
  }),
  SecurityOperation(
    _u,
    'DELETE',
    '${ApiEndpoints.withdrawalBankAccounts}/{bankAccountId}',
    {'accounts.linkedBanks.manage'},
  ),

  // Transfer identity reconfirmation (liveness before a transfer).
  SecurityOperation(
    _u,
    'POST',
    ApiEndpoints.initiateIdentityReconfirmation,
    _anyTransfer,
  ),
  SecurityOperation(
    _u,
    'GET',
    ApiEndpoints.identityReconfirmationTemplate,
    _anyTransfer,
  ),

  // KYC.
  SecurityOperation(_u, 'GET', ApiEndpoints.ownKycStatus, {'kyc'}),
  SecurityOperation(_u, 'POST', ApiEndpoints.initiateIdentityVerification, {
    'kyc.bvn',
    'kyc.nin',
  }),
  SecurityOperation(_u, 'GET', ApiEndpoints.kycProviderConfig, {
    'kyc.governmentId',
    'kyc.bvn',
    'kyc.nin',
  }),
  SecurityOperation(_u, 'GET', ApiEndpoints.governmentIdDocumentTypes, {
    'kyc.governmentId',
  }),
  SecurityOperation(_u, 'POST', ApiEndpoints.initiateGovernmentIdVerification, {
    'kyc.governmentId',
  }),
  SecurityOperation(_u, 'POST', ApiEndpoints.initiateUtilityBillUpload, {
    'kyc.address',
  }),
  SecurityOperation(
    _u,
    'POST',
    '/users/me/kyc/utility-bill/{verificationId}/complete',
    {'kyc.address'},
  ),

  // Core accounts.
  SecurityOperation(_c, 'GET', CoreApiEndpoints.bankAccounts, {
    'accounts.list',
    'savings.flex.view',
    'savings.catalogue',
    'accounts.freeze',
    'activity.transactions',
    ..._anyTransfer,
  }),
  SecurityOperation(_c, 'GET', CoreApiEndpoints.bankProducts, {
    'savings.catalogue',
  }),
  SecurityOperation(_c, 'GET', CoreApiEndpoints.bankAccountTemplate, {
    'accounts.detail',
    'accounts.freeze',
  }),
  SecurityOperation(_c, 'GET', CoreApiEndpoints.bankAccountSummaryTemplate, {
    'accounts.activity',
  }),
  SecurityOperation(
    _c,
    'GET',
    CoreApiEndpoints.bankAccountTransactionsTemplate,
    {'accounts.history', 'activity.transactions'},
  ),
  SecurityOperation(_c, 'GET', CoreApiEndpoints.bankAccountStatementTemplate, {
    'accounts.statement',
  }),
  SecurityOperation(_c, 'POST', CoreApiEndpoints.bankAccountFreezeTemplate, {
    'accounts.freeze',
  }),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.bankAccountUnfreezeOtpTemplate,
    {'accounts.unfreeze'},
  ),
  SecurityOperation(_c, 'POST', CoreApiEndpoints.bankAccountUnfreezeTemplate, {
    'accounts.unfreeze',
  }),
  SecurityOperation(_c, 'PATCH', CoreApiEndpoints.customerTier, {
    'kyc',
    'home',
  }),
  SecurityOperation(_c, 'POST', CoreApiEndpoints.existingCustomerLookup, {
    'accounts.link',
  }),
  SecurityOperation(_c, 'POST', CoreApiEndpoints.existingCustomerConfirm, {
    'accounts.link',
  }),
  SecurityOperation(_c, 'POST', CoreApiEndpoints.existingCustomerOtpResend, {
    'accounts.link',
  }),
  SecurityOperation(_c, 'POST', CoreApiEndpoints.existingCustomerOtpVerify, {
    'accounts.link',
  }),

  // Transfers.
  SecurityOperation(_c, 'GET', CoreApiEndpoints.interbankBanks, {
    'transfers.nameEnquiry',
    'transfers.scanToPay',
  }),
  SecurityOperation(_c, 'POST', CoreApiEndpoints.interbankNameEnquiry, {
    'transfers.nameEnquiry',
    'transfers.scanToPay',
  }),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.intrabankTransferInitiate,
    _intrabankSenders,
  ),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.intrabankTransferPinVerifyTemplate,
    _intrabankSenders,
  ),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.intrabankTransferOtpResendTemplate,
    _intrabankSenders,
  ),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.intrabankTransferOtpVerifyTemplate,
    _intrabankSenders,
  ),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.intrabankTransferFinalizeTemplate,
    _intrabankSenders,
  ),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.interbankTransferInitiate,
    _interbankSenders,
  ),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.interbankTransferPinVerifyTemplate,
    _interbankSenders,
  ),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.interbankTransferOtpResendTemplate,
    _interbankSenders,
  ),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.interbankTransferOtpVerifyTemplate,
    _interbankSenders,
  ),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.interbankTransferFinalizeTemplate,
    _interbankSenders,
  ),
  // Status and re-query of transfers already sent: reads, kept open during
  // a money-movement lockdown so in-flight transfers reconcile.
  SecurityOperation(
    _c,
    'GET',
    CoreApiEndpoints.interbankTransferStatusTemplate,
    {'transfers.status'},
  ),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.interbankTransferRequeryTemplate,
    {'transfers.status'},
  ),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.intrabankTransferRequeryTemplate,
    {'transfers.status'},
  ),
  SecurityOperation(_c, 'GET', CoreApiEndpoints.beneficiaries, {
    'transfers.beneficiaries.view',
    'transfers.beneficiary',
  }),
  SecurityOperation(_c, 'POST', CoreApiEndpoints.beneficiaries, {
    'transfers.beneficiaries.manage',
  }),
  SecurityOperation(_c, 'DELETE', CoreApiEndpoints.beneficiaryTemplate, {
    'transfers.beneficiaries.manage',
  }),

  // Bills, airtime and data.
  SecurityOperation(_c, 'GET', CoreApiEndpoints.billCategories, _billPayers),
  SecurityOperation(
    _c,
    'GET',
    CoreApiEndpoints.billProvidersTemplate,
    _billPayers,
  ),
  SecurityOperation(
    _c,
    'GET',
    CoreApiEndpoints.billProductsTemplate,
    _billPayers,
  ),
  SecurityOperation(_c, 'POST', CoreApiEndpoints.billPayments, _billPayers),

  // Transaction limits.
  SecurityOperation(_c, 'GET', CoreApiEndpoints.transactionLimits, {
    'account.limits.view',
    'account.limits.edit',
  }),
  SecurityOperation(_c, 'POST', CoreApiEndpoints.transactionLimitsInitiate, {
    'account.limits.edit',
  }),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.transactionLimitPinVerifyTemplate,
    {'account.limits.edit'},
  ),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.transactionLimitOtpResendTemplate,
    {'account.limits.edit'},
  ),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.transactionLimitOtpVerifyTemplate,
    {'account.limits.edit'},
  ),
  SecurityOperation(
    _c,
    'POST',
    CoreApiEndpoints.transactionLimitFinalizeTemplate,
    {'account.limits.edit'},
  ),

  // Savings.
  SecurityOperation(_c, 'GET', CoreApiEndpoints.savingsPlans, {
    'savings.plans.view',
  }),
  SecurityOperation(_c, 'GET', CoreApiEndpoints.savingsPlanTemplate, {
    'savings.plans.view',
  }),
  SecurityOperation(_c, 'GET', CoreApiEndpoints.savingsPlanAccrualsTemplate, {
    'savings.plans.view',
  }),
  SecurityOperation(_c, 'POST', CoreApiEndpoints.savingsPlans, {
    'savings.smartSave.create',
    'savings.fixed.create',
  }),
  SecurityOperation(_c, 'POST', CoreApiEndpoints.savingsPlanFundTemplate, {
    'savings.plans.deposit',
  }),
  SecurityOperation(_c, 'POST', CoreApiEndpoints.savingsPlanLiquidateTemplate, {
    'savings.plans.withdraw',
  }),
  SecurityOperation(_c, 'DELETE', CoreApiEndpoints.savingsPlanDeleteTemplate, {
    'savings.plans.delete',
  }),
  SecurityOperation(_c, 'GET', CoreApiEndpoints.savingsProducts, {
    'savings.smartSave.create',
    'savings.fixed.create',
    'savings.catalogue',
  }),
  SecurityOperation(_c, 'GET', CoreApiEndpoints.savingsProductQuoteTemplate, {
    'savings.smartSave.create',
    'savings.fixed.create',
  }),
  SecurityOperation(_c, 'GET', CoreApiEndpoints.flexInterest, {
    'savings.flex.interest',
  }),
  SecurityOperation(_c, 'GET', CoreApiEndpoints.flexInterestAccruals, {
    'savings.flex.interest',
  }),
];

final _compiled = [
  for (final operation in securityOperations)
    (operation: operation, pattern: _templatePattern(operation.template)),
];

/// `{name}` matches one non-empty path segment; everything else is literal.
RegExp _templatePattern(String template) {
  final buffer = StringBuffer('^');
  for (final part in template.split(RegExp(r'(?=\{)|(?<=\})'))) {
    buffer.write(
      part.startsWith('{') && part.endsWith('}')
          ? '[^/]+'
          : RegExp.escape(part),
    );
  }
  buffer.write(r'$');
  return RegExp(buffer.toString());
}

/// The registered operation [method] and [path] name on [backend], or null
/// when none matches. [path] may be absolute, carry a query or the
/// `/api/v1` prefix; it is normalized first. An absolute URL on another
/// host never matches.
SecurityOperation? findSecurityOperation(
  ApiBackend backend,
  String method,
  String path, {
  Uri? baseUri,
}) {
  final uri = Uri.tryParse(path);
  if (uri == null) return null;
  if (uri.hasScheme && baseUri != null && uri.origin != baseUri.origin) {
    return null;
  }
  final normalized = ApiEndpoints.normalize(uri.path);
  if (normalized.contains('..') || normalized.contains('//')) return null;
  final upper = method.toUpperCase();
  for (final (:operation, :pattern) in _compiled) {
    if (operation.backend == backend &&
        operation.method == upper &&
        pattern.hasMatch(normalized)) {
      return operation;
    }
  }
  return null;
}

/// Thrown into Dio when the security policy refuses a request. It never
/// left the device, and it is not a session failure.
class SecurityDenied implements Exception {
  const SecurityDenied(this.reasonCode);

  final String reasonCode;

  @override
  String toString() => 'security_denied $reasonCode';
}

/// Refuses a request before it is sent when its operation is unregistered
/// or none of its permissions is allowed. Sits first on both transports.
class SecurityOperationInterceptor extends Interceptor {
  SecurityOperationInterceptor({required this.backend, required this.allows});

  final ApiBackend backend;
  final bool Function(String permission) allows;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final operation = findSecurityOperation(
      backend,
      options.method,
      options.path,
      baseUri: Uri.tryParse(options.baseUrl),
    );
    final reason = operation == null
        ? 'unregistered_operation'
        : operation.system || operation.anyOf.any(allows)
        ? null
        : 'feature_disabled';
    if (reason == null) {
      handler.next(options);
      return;
    }
    handler.reject(
      DioException(
        requestOptions: options,
        type: DioExceptionType.cancel,
        error: SecurityDenied(reason),
        message: 'This feature is not available right now.',
      ),
    );
  }
}
