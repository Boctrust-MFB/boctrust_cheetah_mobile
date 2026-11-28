import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/services.dart';
import '../../../app/session_scoped_notifier.dart';
import '../../onboarding/provider/auth_session_provider.dart';
import '../model/beneficiary_models.dart';
import '../model/bill_models.dart';
import '../model/core_submission_models.dart';
import '../model/interbank_models.dart';
import '../service/core_beneficiary_service.dart';
import '../service/core_bill_service.dart';
import '../service/core_transfer_service.dart';
import 'core_account_activity_providers.dart';
import 'core_account_providers.dart';
import 'core_submission_notifier.dart';
import 'flex_source_check.dart';

// Reads.

final interbankBanksProvider =
    NotifierProvider<
      InterbankBanksNotifier,
      NotifierState<List<CommercialBank>>
    >(InterbankBanksNotifier.new);

class InterbankBanksNotifier
    extends SessionScopedNotifier<List<CommercialBank>> {
  @override
  String get failureMessage => 'Unable to load banks.';

  @override
  Future<NotifierState<List<CommercialBank>>> fetch() =>
      ref.read(coreTransferServiceProvider).getBanks();
}

final billerCategoriesProvider =
    NotifierProvider<
      BillerCategoriesNotifier,
      NotifierState<List<BillerCategory>>
    >(BillerCategoriesNotifier.new);

class BillerCategoriesNotifier
    extends SessionScopedNotifier<List<BillerCategory>> {
  @override
  String get failureMessage => 'Unable to load bill categories.';

  @override
  Future<NotifierState<List<BillerCategory>>> fetch() =>
      ref.read(coreBillServiceProvider).getCategories();
}

final billersProvider =
    NotifierProvider<BillersNotifier, NotifierState<List<Biller>>>(
      BillersNotifier.new,
    );

class BillersNotifier extends SessionScopedNotifier<List<Biller>> {
  @override
  String get failureMessage => 'Unable to load billers.';

  @override
  Future<NotifierState<List<Biller>>> fetch() =>
      ref.read(coreBillServiceProvider).getBillers();
}

final paymentItemsProvider =
    NotifierProvider<PaymentItemsNotifier, NotifierState<List<PaymentItem>>>(
      PaymentItemsNotifier.new,
    );

class PaymentItemsNotifier extends SessionScopedNotifier<List<PaymentItem>> {
  @override
  String get failureMessage => 'Unable to load plans.';

  @override
  Future<NotifierState<List<PaymentItem>>> fetch() =>
      ref.read(coreBillServiceProvider).getPaymentItems();
}

final billCategoriesProvider =
    NotifierProvider<BillCategoriesNotifier, NotifierState<List<BillCategory>>>(
      BillCategoriesNotifier.new,
    );

class BillCategoriesNotifier extends SessionScopedNotifier<List<BillCategory>> {
  @override
  String get failureMessage => 'Unable to load bill categories.';

  @override
  Future<NotifierState<List<BillCategory>>> fetch() =>
      ref.read(coreBillServiceProvider).getBillCategories();
}

/// The providers of one category.
final billProvidersProvider =
    NotifierProvider.family<
      BillProvidersNotifier,
      NotifierState<List<BillProvider>>,
      BillCategoryCode
    >(BillProvidersNotifier.new);

class BillProvidersNotifier extends SessionScopedNotifier<List<BillProvider>> {
  BillProvidersNotifier(this.category);
  final BillCategoryCode category;

  @override
  String get failureMessage => 'Unable to load providers.';

  @override
  Future<NotifierState<List<BillProvider>>> fetch() =>
      ref.read(coreBillServiceProvider).getBillProviders(category);
}

/// The live-priced products of one provider. Call `load()` each time the
/// product step opens.
final billProductsProvider =
    NotifierProvider.family<
      BillProductsNotifier,
      NotifierState<List<BillProduct>>,
      String
    >(BillProductsNotifier.new);

class BillProductsNotifier extends SessionScopedNotifier<List<BillProduct>> {
  BillProductsNotifier(this.providerId);
  final String providerId;

  @override
  String get failureMessage => 'Unable to load plans.';

  @override
  Future<NotifierState<List<BillProduct>>> fetch() =>
      ref.read(coreBillServiceProvider).getBillProducts(providerId);
}

final beneficiariesProvider =
    NotifierProvider<BeneficiariesNotifier, NotifierState<List<Beneficiary>>>(
      BeneficiariesNotifier.new,
    );

/// Saved beneficiaries. Adds and deletes change the list only after Core
/// confirms them.
class BeneficiariesNotifier extends SessionScopedNotifier<List<Beneficiary>> {
  @override
  String get failureMessage => 'Unable to load your beneficiaries.';

  @override
  Future<NotifierState<List<Beneficiary>>> fetch() =>
      ref.read(coreBeneficiaryServiceProvider).list();

  /// Null on success, otherwise the message to show.
  Future<String?> add(Map<String, Object?> body) async {
    final token = ref.read(authSessionProvider)?.accessToken;
    final result = await ref.read(coreBeneficiaryServiceProvider).add(body);
    final saved = result.data;
    if (saved == null) {
      return result.statusCode == 409
          ? 'This beneficiary is already saved.'
          : result.message ?? 'We could not save this beneficiary.';
    }
    // A list load started before the save would land later without it and
    // overwrite the new row, so let it finish first.
    if (isLoadInFlight) await load();
    if (ref.mounted && ref.read(authSessionProvider)?.accessToken == token) {
      final rows = state.data;
      if (rows == null) {
        unawaited(load());
      } else if (!rows.any((row) => row.id == saved.id)) {
        state = NotifierState.done(List.unmodifiable([...rows, saved]));
      }
    }
    return null;
  }

  /// Null on success, otherwise the message to show.
  Future<String?> delete(String id) async {
    final token = ref.read(authSessionProvider)?.accessToken;
    final result = await ref.read(coreBeneficiaryServiceProvider).delete(id);
    if (result.status != ServiceStatus.success) {
      return result.message ?? 'We could not remove this beneficiary.';
    }
    if (ref.mounted && ref.read(authSessionProvider)?.accessToken == token) {
      final rows = state.data;
      if (rows != null) {
        state = NotifierState.done(
          List.unmodifiable(rows.where((row) => row.id != id)),
        );
      }
    }
    return null;
  }
}

// Bill payments: one POST per draft, never retried automatically. Transfers
// go through `coreTransferAttemptProvider`.

final billPaymentProvider =
    NotifierProvider<
      BillPaymentNotifier,
      CoreSubmissionState<BillPaymentDraft>
    >(BillPaymentNotifier.new);

class BillPaymentNotifier extends CoreSubmissionNotifier<BillPaymentDraft> {
  @override
  Future<CoreRejection?> precheck(BillPaymentDraft draft) async =>
      switch (await ref.read(freshFlexDebitCheckProvider)()) {
        FlexDebitCheck.allowed => null,
        FlexDebitCheck.frozen => CoreRejection.billSourcePaused,
        FlexDebitCheck.unconfirmed => CoreRejection.sourceUnconfirmed,
      };

  @override
  void onSettled(CoreSubmissionOutcome outcome) {
    if (outcome is AcceptedSubmission || outcome is UnknownSubmission) {
      unawaited(ref.read(refreshFlexTransactionHistoryProvider)());
      unawaited(ref.read(customerBankAccountsProvider.notifier).load());
    } else if (outcome case RejectedSubmission(
      reason: CoreRejection.accountRestricted,
    )) {
      // Possibly frozen from another device: let Home show it.
      unawaited(ref.read(customerBankAccountsProvider.notifier).load());
    }
  }

  @override
  Future<ServiceResponse<CoreTransferAck>> send(
    BillPaymentDraft draft, {
    String? transactionPin,
  }) => transactionPin == null
      ? Future.value(
          const ServiceResponse.error('Enter a valid transaction PIN.'),
        )
      : ref
            .read(coreBillServiceProvider)
            .pay(draft, transactionPin: transactionPin);
}

final billProductPaymentProvider =
    NotifierProvider<
      BillProductPaymentNotifier,
      CoreSubmissionState<BillProductDraft>
    >(BillProductPaymentNotifier.new);

/// Pays a provider product. A 409 or 422 is a definite rejection, so `reset()`
/// offers "Try again".
class BillProductPaymentNotifier
    extends CoreSubmissionNotifier<BillProductDraft> {
  @override
  Future<CoreRejection?> precheck(BillProductDraft draft) async =>
      switch (await ref.read(freshFlexDebitCheckProvider)()) {
        FlexDebitCheck.allowed => null,
        FlexDebitCheck.frozen => CoreRejection.billSourcePaused,
        FlexDebitCheck.unconfirmed => CoreRejection.sourceUnconfirmed,
      };

  @override
  void onSettled(CoreSubmissionOutcome outcome) {
    if (outcome is AcceptedSubmission || outcome is UnknownSubmission) {
      unawaited(ref.read(refreshFlexTransactionHistoryProvider)());
      unawaited(ref.read(customerBankAccountsProvider.notifier).load());
    } else if (outcome case RejectedSubmission(
      reason: CoreRejection.accountRestricted,
    )) {
      unawaited(ref.read(customerBankAccountsProvider.notifier).load());
    }
  }

  @override
  Future<ServiceResponse<CoreTransferAck>> send(
    BillProductDraft draft, {
    String? transactionPin,
  }) => transactionPin == null
      ? Future.value(
          const ServiceResponse.error('Enter a valid transaction PIN.'),
        )
      : ref
            .read(coreBillServiceProvider)
            .payProduct(draft, transactionPin: transactionPin);
}
