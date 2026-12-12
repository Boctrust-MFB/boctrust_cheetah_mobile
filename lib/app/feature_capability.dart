import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_endpoints.dart';
import 'core_api_endpoints.dart';
import 'security/security_access_controller.dart';
import 'security/security_catalog.dart';
import 'services.dart';

/// The service an operation belongs to. User and Core paths are never
/// interchangeable, even when they look alike.
enum ApiBackend { user, core }

typedef ApiOperation = ({ApiBackend backend, String method, String path});

enum FeatureAvailability { available, comingSoon, unavailable }

/// Every customer-facing flow the app can show. Read-only displays and the
/// actions on them are separate capabilities: a screen may be viewable while
/// each action on it stays unavailable until its own contract exists.
enum FeatureCapability {
  // Live read-only displays.
  flexSavingsView,
  savingsCatalogueView,
  linkedBanksView,
  // Live actions with an endpoint, typed models, service and provider.
  linkedBanksManage,
  kycIdentity,
  kycGovernmentId,
  kycUtilityBill,
  passwordPinControls,
  // Device-only settings.
  notificationPreferences,
  accessibilityPreferences,
  // Actions without a contract yet, one capability per action.
  flexTopUp,
  flexWithdraw,
  flexStatement,
  flexAutoSave,
  smartSaveCreate,
  fixedDepositCreate,
  padiCreate,
  padiJoin,
  savingsPlansView,
  flexInterestView,
  savingsPlanDeposit,
  savingsPlanEdit,
  savingsPlanWithdraw,
  savingsPlanDelete,
  deviceSessions,
  accountDeletion,
  accountStatement,
  freezeAccount,
  biometricLogin,
  biometricTransfers,
  transactionLimitsEdit,
  transactionLimitsView,
  changeMobile,
  walletFunding,
  cardFunding,
  transfers,
  beneficiaries,
  transactionHistory,
  transactionReceipts,
  receiptSharing,
  airtime,
  data,
  bills,
  scanToPay,
  // Core mobile banking slices, unavailable until each is registered.
  boctrustTransfers,
  interbankTransfers,
  coreAccountActivity,
  coreAccountHistory,
  // Unavailable: Core answers 404 "Bank account was not found for this
  // customer." for linked numbers on summary and transactions (6 December).
  // Register with bankAccountSummaryTemplate and
  // bankAccountTransactionsTemplate when Core enables them.
  linkedAccountActivity,
  // Unavailable until Core enables the statement for linked numbers (same
  // account-scoped family as above). Register with
  // bankAccountStatementTemplate when it does.
  linkedAccountStatement,
  // Unavailable until Core confirms freeze, unfreeze/otp and unfreeze accept linked account numbers. Register like freezeAccount when it does.
  linkedAccountFreeze,
  // Products that have not launched.
  loans,
  cards,
}

class CapabilityRequirement {
  const CapabilityRequirement({
    this.operations = const {},
    this.localOnly = false,
    this.comingSoon = false,
    this.stagingOnly = false,
  });

  /// Every endpoint the action needs. Listed only once the endpoint, typed
  /// request/response models, service method and provider mapping all exist.
  final Set<ApiOperation> operations;

  /// A device-only feature that needs no API.
  final bool localOnly;

  /// A product that has not launched.
  final bool comingSoon;

  /// Reachable only in staging builds: the endpoints exist but their
  /// response schemas, success semantics or authorization are not yet
  /// published, so staging verifies them against live responses first.
  final bool stagingOnly;
}

const _withdrawalBankAccountById =
    '${ApiEndpoints.withdrawalBankAccounts}/{bankAccountId}';
const _completeUtilityBillUpload =
    '/users/me/kyc/utility-bill/{verificationId}/complete';

// Core's categories → providers → products bill flow.
const _billPayment = CapabilityRequirement(
  stagingOnly: false,
  operations: {
    (
      backend: ApiBackend.core,
      method: 'GET',
      path: CoreApiEndpoints.billCategories,
    ),
    (
      backend: ApiBackend.core,
      method: 'GET',
      path: CoreApiEndpoints.billProvidersTemplate,
    ),
    (
      backend: ApiBackend.core,
      method: 'GET',
      path: CoreApiEndpoints.billProductsTemplate,
    ),
    (
      backend: ApiBackend.core,
      method: 'POST',
      path: CoreApiEndpoints.billPayments,
    ),
  },
);

/// The single source of truth for what the app may do. A capability missing
/// from this map has no contract and is unavailable.
const capabilityRequirements = <FeatureCapability, CapabilityRequirement>{
  FeatureCapability.flexSavingsView: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.bankAccounts,
      ),
    },
  ),
  FeatureCapability.savingsCatalogueView: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.bankAccounts,
      ),
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.bankProducts,
      ),
    },
  ),
  FeatureCapability.linkedBanksView: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.user,
        method: 'GET',
        path: ApiEndpoints.withdrawalBankAccounts,
      ),
      (
        backend: ApiBackend.user,
        method: 'GET',
        path: _withdrawalBankAccountById,
      ),
    },
  ),
  FeatureCapability.linkedBanksManage: CapabilityRequirement(
    operations: {
      (backend: ApiBackend.user, method: 'GET', path: ApiEndpoints.banks),
      (
        backend: ApiBackend.user,
        method: 'POST',
        path: ApiEndpoints.resolveWithdrawalBankAccount,
      ),
      (
        backend: ApiBackend.user,
        method: 'POST',
        path: ApiEndpoints.withdrawalBankAccounts,
      ),
      (
        backend: ApiBackend.user,
        method: 'DELETE',
        path: _withdrawalBankAccountById,
      ),
    },
  ),
  FeatureCapability.kycIdentity: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.user,
        method: 'GET',
        path: ApiEndpoints.ownKycStatus,
      ),
      (
        backend: ApiBackend.user,
        method: 'POST',
        path: ApiEndpoints.initiateIdentityVerification,
      ),
    },
  ),
  FeatureCapability.kycGovernmentId: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.user,
        method: 'GET',
        path: ApiEndpoints.ownKycStatus,
      ),
      (
        backend: ApiBackend.user,
        method: 'POST',
        path: ApiEndpoints.initiateGovernmentIdVerification,
      ),
      (
        backend: ApiBackend.user,
        method: 'GET',
        path: ApiEndpoints.kycProviderConfig,
      ),
      (
        backend: ApiBackend.user,
        method: 'GET',
        path: ApiEndpoints.governmentIdDocumentTypes,
      ),
    },
  ),
  FeatureCapability.kycUtilityBill: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.user,
        method: 'POST',
        path: ApiEndpoints.initiateUtilityBillUpload,
      ),
      (
        backend: ApiBackend.user,
        method: 'POST',
        path: _completeUtilityBillUpload,
      ),
    },
  ),
  FeatureCapability.passwordPinControls: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.user,
        method: 'POST',
        path: ApiEndpoints.changePassword,
      ),
      (backend: ApiBackend.user, method: 'POST', path: ApiEndpoints.changePin),
      (
        backend: ApiBackend.user,
        method: 'POST',
        path: ApiEndpoints.verifyCurrentPassword,
      ),
      (
        backend: ApiBackend.user,
        method: 'POST',
        path: ApiEndpoints.verifyCurrentPin,
      ),
    },
  ),
  FeatureCapability.notificationPreferences: CapabilityRequirement(
    localOnly: true,
  ),
  FeatureCapability.accessibilityPreferences: CapabilityRequirement(
    localOnly: true,
  ),
  // The runtime provider still decides whether this device has a usable
  // enrolled biometric.
  FeatureCapability.biometricLogin: CapabilityRequirement(localOnly: true),
  FeatureCapability.biometricTransfers: CapabilityRequirement(localOnly: true),
  // Core mobile banking, live in production since 21 November 2026. Staged
  // transfers initiate, collect the PIN and any OTP, then finalize; only
  // finalize moves money and it waits on `transferAuthorizationReadyProvider`.
  // BOCTRUST uses the customer name enquiry with Boctrust MFB's code, but
  // moves money through the intrabank routes.
  FeatureCapability.boctrustTransfers: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.user,
        method: 'POST',
        path: ApiEndpoints.initiateIdentityReconfirmation,
      ),
      (
        backend: ApiBackend.user,
        method: 'GET',
        path: ApiEndpoints.identityReconfirmationTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.bankAccounts,
      ),
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.interbankBanks,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.interbankNameEnquiry,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.intrabankTransferInitiate,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.intrabankTransferPinVerifyTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.intrabankTransferOtpResendTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.intrabankTransferOtpVerifyTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.intrabankTransferFinalizeTemplate,
      ),
      // A read despite POST: live status of a transfer already sent.
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.intrabankTransferRequeryTemplate,
      ),
    },
  ),
  FeatureCapability.interbankTransfers: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.user,
        method: 'POST',
        path: ApiEndpoints.initiateIdentityReconfirmation,
      ),
      (
        backend: ApiBackend.user,
        method: 'GET',
        path: ApiEndpoints.identityReconfirmationTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.bankAccounts,
      ),
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.interbankBanks,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.interbankNameEnquiry,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.interbankTransferInitiate,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.interbankTransferPinVerifyTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.interbankTransferOtpResendTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.interbankTransferOtpVerifyTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.interbankTransferFinalizeTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.interbankTransferStatusTemplate,
      ),
      // A read despite POST: live status of a transfer already sent.
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.interbankTransferRequeryTemplate,
      ),
    },
  ),
  // Freezing and unfreezing one of the customer's own accounts. Core stops
  // debits; balance and history stay readable. Unfreezing needs the PIN and a
  // sent code.
  FeatureCapability.freezeAccount: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.bankAccountFreezeTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.bankAccountUnfreezeOtpTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.bankAccountUnfreezeTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.bankAccounts,
      ),
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.bankAccountTemplate,
      ),
    },
  ),
  // Live summary of one account.
  FeatureCapability.coreAccountActivity: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.bankAccountSummaryTemplate,
      ),
    },
  ),
  // PDF statement of one of the customer's accounts, saved on the device.
  FeatureCapability.accountStatement: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.bankAccountStatementTemplate,
      ),
    },
  ),
  // The customer's SmartSave and Fixed Deposit plans, read only. Amounts are
  // Naira decimal strings, as Core documents them.
  FeatureCapability.savingsPlansView: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.savingsPlans,
      ),
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.savingsPlanTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.savingsPlanAccrualsTemplate,
      ),
    },
  ),
  // Topping up a plan from Boc Flex. Moves money.
  FeatureCapability.savingsPlanDeposit: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.savingsPlanFundTemplate,
      ),
    },
  ),
  // Withdrawing a plan early into Boc Flex. Moves money.
  FeatureCapability.savingsPlanWithdraw: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.savingsPlanLiquidateTemplate,
      ),
    },
  ),
  // Deleting an empty plan; an open one is cancelled. No money moves.
  FeatureCapability.savingsPlanDelete: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'DELETE',
        path: CoreApiEndpoints.savingsPlanDeleteTemplate,
      ),
    },
  ),
  // Creating a SmartSave or Fixed Deposit plan. Core funds it from Boc Flex.
  FeatureCapability.smartSaveCreate: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.savingsProducts,
      ),
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.savingsProductQuoteTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.savingsPlans,
      ),
    },
  ),
  FeatureCapability.fixedDepositCreate: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.savingsProducts,
      ),
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.savingsProductQuoteTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.savingsPlans,
      ),
    },
  ),
  // The customer's BocFlex interest summary and accrual history, read only.
  FeatureCapability.flexInterestView: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.flexInterest,
      ),
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.flexInterestAccruals,
      ),
    },
  ),
  // The customer's effective transfer and bill-payment limits, read only.
  FeatureCapability.transactionLimitsView: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.transactionLimits,
      ),
    },
  ),
  // Changing the customer's own limits: initiate, PIN verify, OTP verify,
  // then a bodyless finalize. Moves no money, so the transfer gate does not
  // apply. Viewing needs only the GET above.
  FeatureCapability.transactionLimitsEdit: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.transactionLimits,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.transactionLimitsInitiate,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.transactionLimitPinVerifyTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.transactionLimitOtpResendTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.transactionLimitOtpVerifyTemplate,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.transactionLimitFinalizeTemplate,
      ),
    },
  ),
  // The Payments history is the Flex account's own transactions.
  FeatureCapability.transactionHistory: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.bankAccounts,
      ),
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.bankAccountTransactionsTemplate,
      ),
    },
  ),
  // Live history of one account. Rows stay unshown until their item schema
  // is confirmed; only whether the period has activity is displayed.
  FeatureCapability.coreAccountHistory: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.bankAccountTransactionsTemplate,
      ),
    },
  ),
  // The photo is read on the device; Core only verifies the recipient name.
  FeatureCapability.scanToPay: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.interbankNameEnquiry,
      ),
    },
  ),
  FeatureCapability.airtime: _billPayment,
  FeatureCapability.data: _billPayment,
  FeatureCapability.bills: _billPayment,
  FeatureCapability.beneficiaries: CapabilityRequirement(
    operations: {
      (
        backend: ApiBackend.core,
        method: 'GET',
        path: CoreApiEndpoints.beneficiaries,
      ),
      (
        backend: ApiBackend.core,
        method: 'POST',
        path: CoreApiEndpoints.beneficiaries,
      ),
      (
        backend: ApiBackend.core,
        method: 'DELETE',
        path: CoreApiEndpoints.beneficiaryTemplate,
      ),
    },
  ),
  FeatureCapability.loans: CapabilityRequirement(comingSoon: true),
  FeatureCapability.cards: CapabilityRequirement(comingSoon: true),
};

/// Availability of [requirement] given which backends this build can reach.
///
/// A capability is available only when every backend its operations need is
/// configured; a missing Core transport never affects a User capability.
FeatureAvailability availabilityFor(
  CapabilityRequirement? requirement, {
  required Set<ApiBackend> configuredBackends,
  bool staging = false,
}) {
  if (requirement == null) return FeatureAvailability.unavailable;
  if (requirement.comingSoon) return FeatureAvailability.comingSoon;
  if (requirement.stagingOnly && !staging) {
    return FeatureAvailability.unavailable;
  }
  if (requirement.localOnly) return FeatureAvailability.available;
  if (requirement.operations.isEmpty) return FeatureAvailability.unavailable;
  final reachable = requirement.operations.every(
    (operation) => configuredBackends.contains(operation.backend),
  );
  return reachable
      ? FeatureAvailability.available
      : FeatureAvailability.unavailable;
}

/// The backends this build can reach. User is always configured; Core only
/// when `CORE_BASE_URL` is set.
final configuredApiBackendsProvider = Provider<Set<ApiBackend>>(
  (ref) => {ApiBackend.user, if (Env.hasCoreBaseUrl) ApiBackend.core},
);

/// Screens read availability through this provider so tests can override a
/// single capability without touching the registry.
///
/// A ready capability is also checked against the security policy: its
/// permission must be allowed for the signed-in subject, so a Remote Config
/// switch can only take a capability away, never add an unready one.
final featureAvailabilityProvider =
    Provider.family<FeatureAvailability, FeatureCapability>((ref, capability) {
      final readiness = availabilityFor(
        capabilityRequirements[capability],
        configuredBackends: ref.watch(configuredApiBackendsProvider),
        staging: ref.watch(stagingModeProvider),
      );
      if (!readiness.isAvailable) return readiness;
      final permission = capabilityPermissions[capability];
      final allowed =
          permission != null &&
          ref.watch(securityPermissionProvider(permission));
      return allowed ? readiness : FeatureAvailability.unavailable;
    });

extension FeatureAvailabilityX on FeatureAvailability {
  bool get isAvailable => this == FeatureAvailability.available;
}

/// Whether transfers may be sent with a transaction PIN. On since
/// 7 October 2026 (Kenechukwu), revised 10 October to the Swagger, the source
/// of truth: the transaction PIN goes to `{reference}/pin/verify` and the OTP
/// to `{reference}/otp/verify`, each answering 401 when wrong; finalize has
/// no body and carries no credential.
const kTransferAuthorizationEvidenceReady = true;

/// Every transfer PIN submit path checks this first. While false, no
/// PIN-authorized transfer is sent. Open in every build since
/// 21 November 2026.
final transferAuthorizationReadyProvider = Provider<bool>(
  (ref) => kTransferAuthorizationEvidenceReady,
);
