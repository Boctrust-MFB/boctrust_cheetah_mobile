/// Paths on the Core Service, relative to `$CORE_BASE_URL/v1`.
///
/// Core and User Service endpoints never share a constant set or a transport:
/// these go only through `coreApiServiceProvider`.
abstract final class CoreApiEndpoints {
  static const bankAccounts = '/me/bank-accounts';
  static const bankProducts = '/bank-products';

  /// Existing-customer linking. None of these paths carry an identifier.
  static const existingCustomerLookup = '/me/existing-customer/lookup';
  static const existingCustomerConfirm = '/me/existing-customer/confirm';
  static const existingCustomerOtpResend = '/me/existing-customer/otp/resend';
  static const existingCustomerOtpVerify = '/me/existing-customer/otp/verify';

  /// Re-syncs the caller's KYC tier onto their Core accounts. No body; safe
  /// to call at any time, 404 before any account is opened.
  static const customerTier = '/me/customer-biodata/tier';

  /// One of the caller's accounts; [accountNumber] is one path segment.
  static String bankAccount(String accountNumber) =>
      '$bankAccounts/${Uri.encodeComponent(accountNumber)}';
  static const bankAccountTemplate = '$bankAccounts/{accountNumber}';

  /// Live summary of one of the caller's accounts.
  static String bankAccountSummary(String accountNumber) =>
      '${bankAccount(accountNumber)}/summary';
  static const bankAccountSummaryTemplate =
      '$bankAccounts/{accountNumber}/summary';

  /// Live transaction history of one of the caller's accounts.
  static String bankAccountTransactions(String accountNumber) =>
      '${bankAccount(accountNumber)}/transactions';
  static const bankAccountTransactionsTemplate =
      '$bankAccounts/{accountNumber}/transactions';

  /// GET: a PDF statement of one account over `fromDate`..`toDate`.
  static String bankAccountStatement(String accountNumber) =>
      '${bankAccount(accountNumber)}/statement';
  static const bankAccountStatementTemplate =
      '$bankAccounts/{accountNumber}/statement';

  /// Freezes one of the caller's accounts against debits.
  static String bankAccountFreeze(String accountNumber) =>
      '${bankAccount(accountNumber)}/freeze';
  static const bankAccountFreezeTemplate =
      '$bankAccounts/{accountNumber}/freeze';

  /// Sends the code that confirms an unfreeze. Calling it again resends.
  static String bankAccountUnfreezeOtp(String accountNumber) =>
      '${bankAccount(accountNumber)}/unfreeze/otp';
  static const bankAccountUnfreezeOtpTemplate =
      '$bankAccounts/{accountNumber}/unfreeze/otp';

  /// Unfreezes one of the caller's accounts with the PIN and the sent code.
  static String bankAccountUnfreeze(String accountNumber) =>
      '${bankAccount(accountNumber)}/unfreeze';
  static const bankAccountUnfreezeTemplate =
      '$bankAccounts/{accountNumber}/unfreeze';

  /// Prefix of the staged intrabank routes. The bare path is no longer a
  /// documented submit route.
  static const intrabankTransfers = '/me/intrabank/transfers';

  /// BocFlex → another BOCTRUST customer: records a pending transfer.
  static const intrabankTransferInitiate = '$intrabankTransfers/initiate';

  /// Verifies the PIN and has Core send the OTP when one is required.
  static String intrabankTransferPinVerify(String reference) =>
      '$intrabankTransfers/${Uri.encodeComponent(reference)}/pin/verify';
  static const intrabankTransferPinVerifyTemplate =
      '$intrabankTransfers/{reference}/pin/verify';
  static String intrabankTransferOtpResend(String reference) =>
      '$intrabankTransfers/${Uri.encodeComponent(reference)}/otp/resend';
  static const intrabankTransferOtpResendTemplate =
      '$intrabankTransfers/{reference}/otp/resend';
  static String intrabankTransferOtpVerify(String reference) =>
      '$intrabankTransfers/${Uri.encodeComponent(reference)}/otp/verify';
  static const intrabankTransferOtpVerifyTemplate =
      '$intrabankTransfers/{reference}/otp/verify';

  /// Moves the money of a pending intrabank transfer.
  static String intrabankTransferFinalize(String reference) =>
      '$intrabankTransfers/${Uri.encodeComponent(reference)}/finalize';
  static const intrabankTransferFinalizeTemplate =
      '$intrabankTransfers/{reference}/finalize';

  static const interbankBanks = '/me/interbank/banks';
  static const interbankNameEnquiry = '/me/interbank/name-enquiry';

  /// Prefix of the staged interbank routes. The bare path is no longer a
  /// documented submit route.
  static const interbankTransfers = '/me/interbank/transfers';

  /// BocFlex → another bank: records a pending transfer.
  static const interbankTransferInitiate = '$interbankTransfers/initiate';

  /// Verifies the PIN and has Core send the OTP when one is required.
  static String interbankTransferPinVerify(String reference) =>
      '$interbankTransfers/${Uri.encodeComponent(reference)}/pin/verify';
  static const interbankTransferPinVerifyTemplate =
      '$interbankTransfers/{reference}/pin/verify';
  static String interbankTransferOtpResend(String reference) =>
      '$interbankTransfers/${Uri.encodeComponent(reference)}/otp/resend';
  static const interbankTransferOtpResendTemplate =
      '$interbankTransfers/{reference}/otp/resend';
  static String interbankTransferOtpVerify(String reference) =>
      '$interbankTransfers/${Uri.encodeComponent(reference)}/otp/verify';
  static const interbankTransferOtpVerifyTemplate =
      '$interbankTransfers/{reference}/otp/verify';

  /// Moves the money of a pending interbank transfer.
  static String interbankTransferFinalize(String reference) =>
      '$interbankTransfers/${Uri.encodeComponent(reference)}/finalize';
  static const interbankTransferFinalizeTemplate =
      '$interbankTransfers/{reference}/finalize';

  /// Status of an interbank transfer; [reference] is one path segment.
  static String interbankTransferStatus(String reference) =>
      '$interbankTransfers/${Uri.encodeComponent(reference)}/status';
  static const interbankTransferStatusTemplate =
      '$interbankTransfers/{reference}/status';

  /// Live BankOne status of an interbank transfer, by its
  /// `transactionReference`. A read despite the POST method.
  static String interbankTransferRequery(String transactionReference) =>
      '$interbankTransfers/${Uri.encodeComponent(transactionReference)}'
      '/requery';
  static const interbankTransferRequeryTemplate =
      '$interbankTransfers/{reference}/requery';

  /// Live BankOne status of an intrabank transfer or withdrawal, by its
  /// `retrievalReference`. A read despite the POST method.
  static String intrabankTransferRequery(String retrievalReference) =>
      '$intrabankTransfers/${Uri.encodeComponent(retrievalReference)}'
      '/requery';
  static const intrabankTransferRequeryTemplate =
      '$intrabankTransfers/{retrievalReference}/requery';

  static const billPayments = '/me/bills/payments';

  /// Category → provider → product catalogue; [category] is the wire value
  /// (`cable_tv`, `electricity`, `airtime`, `data`).
  static const billCategories = '/me/bills/categories';
  static String billProviders(String category) =>
      '$billCategories/${Uri.encodeComponent(category)}/providers';
  static const billProvidersTemplate = '$billCategories/{category}/providers';
  static String billProducts(String providerId) =>
      '/me/bills/providers/${Uri.encodeComponent(providerId)}/products';
  static const billProductsTemplate =
      '/me/bills/providers/{providerId}/products';

  /// The caller's transfer and bill-payment limits.
  static const transactionLimits = '/me/transaction-limits';

  /// Starts a limit change; PIN and OTP verify, then a bodyless finalize.
  static const transactionLimitsInitiate = '$transactionLimits/initiate';
  static String transactionLimitPinVerify(String reference) =>
      '$transactionLimits/${Uri.encodeComponent(reference)}/pin/verify';
  static const transactionLimitPinVerifyTemplate =
      '$transactionLimits/{reference}/pin/verify';
  static String transactionLimitOtpResend(String reference) =>
      '$transactionLimits/${Uri.encodeComponent(reference)}/otp/resend';
  static const transactionLimitOtpResendTemplate =
      '$transactionLimits/{reference}/otp/resend';
  static String transactionLimitOtpVerify(String reference) =>
      '$transactionLimits/${Uri.encodeComponent(reference)}/otp/verify';
  static const transactionLimitOtpVerifyTemplate =
      '$transactionLimits/{reference}/otp/verify';
  static String transactionLimitFinalize(String reference) =>
      '$transactionLimits/${Uri.encodeComponent(reference)}/finalize';
  static const transactionLimitFinalizeTemplate =
      '$transactionLimits/{reference}/finalize';

  /// The caller's savings plans, grouped by product. A POST creates one,
  /// funded from Boc Flex.
  static const savingsPlans = '/me/savings-plans';

  /// One of the caller's savings plans; [planId] is one path segment.
  static String savingsPlan(String planId) =>
      '$savingsPlans/${Uri.encodeComponent(planId)}';
  static const savingsPlanTemplate = '$savingsPlans/{planId}';

  /// One plan's daily interest, newest first; [planId] is one path segment.
  static String savingsPlanAccruals(String planId) =>
      '${savingsPlan(planId)}/accruals';
  static const savingsPlanAccrualsTemplate = '$savingsPlanTemplate/accruals';

  /// Tops up one plan from Boc Flex; [planId] is one path segment.
  static String savingsPlanFund(String planId) => '${savingsPlan(planId)}/fund';
  static const savingsPlanFundTemplate = '$savingsPlanTemplate/fund';

  /// Withdraws one plan early into Boc Flex; [planId] is one path segment.
  static String savingsPlanLiquidate(String planId) =>
      '${savingsPlan(planId)}/liquidate';
  static const savingsPlanLiquidateTemplate = '$savingsPlanTemplate/liquidate';

  /// Deletes one plan that holds no money; [planId] is one path segment.
  /// An open plan is cancelled. No request body.
  static String savingsPlanDelete(String planId) => savingsPlan(planId);
  static const savingsPlanDeleteTemplate = savingsPlanTemplate;

  /// The SmartSave and Fixed Deposit products a plan can be opened on, with
  /// their duration bounds and rate bands.
  static const savingsProducts = '/me/savings-products';

  /// GET with exactly one of `tenorDays` or `endDate`: the rate, first-deposit
  /// limits and maturity creation would apply. [productCode] is one segment.
  static String savingsProductQuote(String productCode) =>
      '$savingsProducts/${Uri.encodeComponent(productCode)}/quote';
  static const savingsProductQuoteTemplate =
      '$savingsProducts/{productCode}/quote';

  /// The caller's BocFlex interest summary and its accrual history.
  static const flexInterest = '/me/bocflex/interest';
  static const flexInterestAccruals = '/me/bocflex/interest/accruals';

  static const beneficiaries = '/me/beneficiaries';

  /// One saved beneficiary; [id] is one path segment.
  static String beneficiary(String id) =>
      '$beneficiaries/${Uri.encodeComponent(id)}';
  static const beneficiaryTemplate = '$beneficiaries/{beneficiaryId}';

  /// Every Core POST that moves money. Re-query POSTs are reads and are
  /// deliberately absent.
  static const moneyMoving = {
    billPayments,
    intrabankTransferFinalizeTemplate,
    interbankTransferFinalizeTemplate,
    savingsPlanFundTemplate,
    savingsPlanLiquidateTemplate,
    savingsPlans,
  };
}
