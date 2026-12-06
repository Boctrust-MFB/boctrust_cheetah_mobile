import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/feature_capability.dart';
import '../../../app/services.dart';
import '../../../app/session_scoped_notifier.dart';
import '../../account/provider/user_providers.dart';
import '../../onboarding/provider/auth_session_provider.dart';
import '../model/bank_product_models.dart';
import '../model/customer_bank_account_models.dart';
import '../service/core_account_service.dart';

final customerBankAccountsProvider =
    NotifierProvider<
      CustomerBankAccountsNotifier,
      NotifierState<CustomerBankAccountsData>
    >(CustomerBankAccountsNotifier.new);

final coreBankProductsProvider =
    NotifierProvider<
      CoreBankProductsNotifier,
      NotifierState<List<CoreBankProduct>>
    >(CoreBankProductsNotifier.new);

class CustomerBankAccountsNotifier
    extends SessionScopedNotifier<CustomerBankAccountsData> {
  @override
  String get failureMessage => 'Unable to load your account balances.';

  @override
  Future<NotifierState<CustomerBankAccountsData>> fetch() async {
    final previous = state.data; // _load set loading(data: retained) already
    final result = await ref.read(coreAccountServiceProvider).getBankAccounts();
    final data = result.data;
    if (data == null || !result.isDone) return result;
    return NotifierState.done(
      data.carryExistingFrom(previous),
      message: result.message,
      statusCode: result.statusCode,
      meta: result.meta,
    );
  }

  /// Waits for a load that is already running; true when there was one.
  Future<bool> settleLoad() async {
    if (!isLoadInFlight) return false;
    await load();
    return true;
  }

  /// Refreshes one account's live balance in place, so every screen reading
  /// the list sees it. A failed or stale refresh leaves the list unchanged.
  /// Returns whether the fresh account was applied.
  Future<bool> refreshAccount(String accountNumber) async {
    final accessToken = ref.read(authSessionProvider)?.accessToken;
    final before = state.data;
    // A full load already refreshes every balance; never compete with it.
    if (before == null || accessToken == null || isLoadInFlight) return false;
    // Only product accounts have a single-account read; a linked account has
    // none, so it is confirmed from a full reload instead.
    if (!before.accounts.any((a) => a.accountNumber == accountNumber)) {
      return false;
    }
    final result = await ref
        .read(coreAccountServiceProvider)
        .getBankAccount(accountNumber);
    final account = result.data;
    // Dropped when the list changed meanwhile (a reload, clear or session
    // change), so a late single result never overwrites newer data.
    if (!ref.mounted ||
        account == null ||
        !identical(state.data, before) ||
        ref.read(authSessionProvider)?.accessToken != accessToken) {
      return false;
    }
    state = NotifierState.done(before.withAccount(account));
    return true;
  }
}

class CoreBankProductsNotifier
    extends SessionScopedNotifier<List<CoreBankProduct>> {
  @override
  String get failureMessage => 'Unable to load savings products.';

  @override
  Future<NotifierState<List<CoreBankProduct>>> fetch() =>
      ref.read(coreAccountServiceProvider).getBankProducts();
}

/// Keeps Core's account tier in step with the User Service KYC tier: each
/// time the signed-in user's tier is seen at a new value, Core is asked once
/// to re-sync. Watched from Home.
final coreTierSyncProvider = Provider<void>((ref) {
  final userId = ref.watch(
    authSessionProvider.select((session) => session?.userId),
  );
  final tier = ref.watch(
    userTierProvider.select((s) => s.data?.currentTierSummary.tier),
  );
  if (userId == null || tier == null) return;
  if (!ref.watch(configuredApiBackendsProvider).contains(ApiBackend.core)) {
    return;
  }
  final key = '$userId:$tier';
  if (_syncedTiers.add(key)) {
    unawaited(
      ref.read(coreAccountServiceProvider).refreshTier().then((result) {
        // A failure is retried the next time the tier is seen.
        if (result.status != ServiceStatus.success) _syncedTiers.remove(key);
      }),
    );
  }
});

final _syncedTiers = <String>{};
