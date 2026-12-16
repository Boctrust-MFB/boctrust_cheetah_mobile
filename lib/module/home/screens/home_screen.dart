import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:intl/intl.dart';

import '../../../app/api_logger.dart';
import '../../../app/app_router.dart';
import '../../../app/app_version_label.dart';
import '../../../app/boc_icons.dart';
import '../../../app/feature_capability.dart';
import '../../../app/route_arguments.dart';
import '../../../app/services.dart';
import '../../../app/theme.dart';
import '../../../utils/utils.dart';
import '../../account/model/user_restrictions_model.dart';
import '../../account/provider/user_providers.dart';
import '../../account/screens/contact_verification.dart';
import '../../app_flow/app_ui.dart';
import '../../app_flow/flow_page.dart';
import '../../core_banking/model/customer_bank_account_models.dart';
import '../../core_banking/model/core_account_transactions.dart';
import '../../core_banking/model/flex_balance.dart';
import '../../core_banking/provider/core_account_activity_providers.dart';
import '../../core_banking/provider/core_account_providers.dart';
import '../../core_banking/provider/core_payments_providers.dart';
import '../../core_banking/provider/existing_customer_flow_provider.dart';
import '../../core_banking/screens/bank_account_copy.dart';
import '../../core_banking/screens/core_flow_widgets.dart';
import '../../core_banking/screens/account_freeze_flow.dart';
import '../../core_banking/screens/frozen_account_banner.dart';
import '../../core_banking/screens/core_transaction_detail_sheet.dart';
import '../../core_banking/screens/existing_customer_link_sheet.dart';
import '../../kyc/model/kyc_contact_requirement.dart';
import '../../notifications/provider/user_notification_providers.dart';
import '../../onboarding/provider/auth_session_provider.dart';
import '../../savings/model/savings_plan_models.dart';
import '../../savings/provider/flex_interest_provider.dart';
import '../../savings/provider/savings_plan_provider.dart';
import '../../send/screens/send_screens.dart';
import '../model/home_transaction_kind.dart';
import '../model/home_account_carousel_item.dart';
import 'home_accounts_carousel.dart';
import 'home_bank_account_card.dart';
import 'funding_account_copy.dart';
import '../model/user_home_model.dart';
import '../provider/home_flow_summary_provider.dart';
import '../provider/home_provider.dart';
import 'home_notices.dart';
import 'home_promo_strip.dart';
import 'home_savings_card.dart';
import 'home_send_to_row.dart';

/// The signed-in landing page.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends FlowPageState<HomeScreen> {
  @override
  Widget build(BuildContext context) => popScope(_homeScreen());
}

extension HomeScreenParts on FlowPageState {
  Widget _homeScreen() {
    final profileState = ref.watch(userProfileProvider);
    final tierState = ref.watch(userTierProvider);
    final homeState = ref.watch(userHomeProvider);
    final accountsState = ref.watch(customerBankAccountsProvider);
    final session = ref.watch(authSessionProvider);
    final profile = profileState.data;
    final tier = tierState.data;

    if (profileState.status == ServiceStatus.idle && session != null) {
      Future<void>.microtask(ref.read(userProfileProvider.notifier).load);
    }
    if (tierState.status == ServiceStatus.idle && session != null) {
      Future<void>.microtask(ref.read(userTierProvider.notifier).load);
    }
    if (homeState.status == ServiceStatus.idle && session != null) {
      Future<void>.microtask(ref.read(userHomeProvider.notifier).load);
    }
    if (accountsState.status == ServiceStatus.idle && session != null) {
      Future<void>.microtask(
        ref.read(customerBankAccountsProvider.notifier).load,
      );
    }
    final restrictionsState = ref.watch(userRestrictionsProvider);
    final unreadState = ref.watch(unreadNotificationCountProvider);
    if (restrictionsState.status == ServiceStatus.idle && session != null) {
      Future<void>.microtask(ref.read(userRestrictionsProvider.notifier).load);
    }
    if (unreadState.status == ServiceStatus.idle && session != null) {
      Future<void>.microtask(
        ref.read(unreadNotificationCountProvider.notifier).load,
      );
    }
    ref.watch(coreTierSyncProvider);
    final existingAction = ref
        .watch(existingCustomerFlowProvider)
        .effectiveAction(accountsState.data?.existingCustomerAction);
    promptExistingCustomerIfNeeded(context, ref, existingAction);
    final unread = unreadState.data ?? 0;
    final restrictions = restrictionsState.data;

    final displayName = profile?.displayName ?? 'BOCTRUST customer';
    final firstName = profile?.firstName?.trim().isNotEmpty == true
        ? profile!.firstName!.trim()
        : 'Customer';
    final topTier = tier?.tiers.fold<int>(
      0,
      (highest, card) => card.tier > highest ? card.tier : highest,
    );
    final contactsReadyForKyc = areContactsReadyForKyc(profile);
    final hasHigherTier =
        tier != null && topTier != null && tier.currentTier < topTier;
    // Fully verified customers have no KYC left, so no contact prompt.
    final kycRemaining = tier == null || hasHigherTier;
    final canUpgrade = hasHigherTier && contactsReadyForKyc;
    final colors = context.bocColors;
    final theme = Theme.of(context);
    final wallet = _homeWalletSection(accountsState, homeState);
    final projection = buildHomeAccountCarouselItems(accountsState.data);
    final otherAccounts = accountsState.data?.existingAccounts;
    final otherStale =
        accountsState.data?.existingAccountsStale == true ||
        accountsState.isError;
    final otherUnavailable =
        (otherStale && (otherAccounts == null || otherAccounts.isEmpty)) ||
        (accountsState.data != null && otherAccounts == null);
    final otherNotice = otherUnavailable
        ? "We couldn't load your other accounts"
        : otherStale && otherAccounts?.isNotEmpty == true
        ? 'Other account balances may be out of date'
        : projection.hasConflictingAccounts
        ? "Some other accounts couldn't be displayed"
        : null;
    // Product overlaps follow the destination's Core gate. Genuinely linked
    // accounts can open their list-backed detail page without Core reads.
    final productDetailsAvailable = ref
        .watch(
          featureAvailabilityProvider(FeatureCapability.coreAccountActivity),
        )
        .isAvailable;
    final walletHasData =
        resolveFlexBalance(
          core: accountsState.data,
          wallet: homeState.data?.flexWallet,
        ) !=
        null;
    final notices = [
      ?existingCustomerNotice(context, existingAction),
      if (profileState.isError || tierState.isError)
        HomeNotice(
          icon: IconsaxPlusLinear.warning_2,
          title: "Some account details didn't load",
          tone: ApiStateTone.warning,
          actionLabel: 'Retry',
          onTap: () async {
            await Future.wait([
              ref.read(userProfileProvider.notifier).load(),
              ref.read(userTierProvider.notifier).load(),
            ]);
          },
        ),
      if (wallet.balanceStale)
        HomeNotice(
          icon: IconsaxPlusLinear.warning_2,
          title: "Couldn't refresh your balance",
          tone: ApiStateTone.warning,
          actionLabel: 'Retry',
          onTap: _retryWallet,
        )
      else if (wallet.balanceMissing)
        HomeNotice(
          icon: IconsaxPlusLinear.wallet_remove,
          title: 'Balance unavailable',
          tone: ApiStateTone.warning,
          actionLabel: 'Retry',
          onTap: _retryWallet,
        ),
      if (profile != null && !contactsReadyForKyc && kycRemaining)
        HomeNotice(
          icon: IconsaxPlusLinear.sms,
          title: 'Verify your ${missingKycContacts(profile)}',
          tone: ApiStateTone.info,
          onTap: () async {
            if (await ensureContactsForKyc() && mounted) {
              await Navigator.of(context).pushNamed(AppRoutes.tierOverview);
            }
          },
        ),
    ];

    // Read only once the wallet section has data, so a failing wallet does
    // not also start the rate read.
    final flexRate =
        walletHasData &&
            ref
                .watch(
                  featureAvailabilityProvider(
                    FeatureCapability.flexInterestView,
                  ),
                )
                .isAvailable
        ? ref.watch(flexInterestProvider).value?.data?.ratePercent?.trim()
        : null;
    final promos = [
      if (canUpgrade)
        HomePromo(
          icon: IconsaxPlusLinear.shield_tick,
          title: 'Upgrade to Tier ${tier.currentTier + 1}',
          subtitle: 'Higher limits in a few steps',
          background: colors.goldPale,
          foreground: colors.goldStrong,
          onTap: () => go(AppRoutes.tierOverview),
        ),
      if (flexRate != null && flexRate.isNotEmpty)
        HomePromo(
          icon: BocIcons.savings,
          title: 'Earn $flexRate% a year on Flex',
          // Accrual is daily but paid monthly on the Flex screen, so no
          // "added daily" line that would contradict it.
          subtitle: '',
          background: colors.flexContainer,
          foreground: colors.flexAccent,
          onTap: () => go(AppRoutes.flexSave),
        ),
      if (ref
          .watch(featureAvailabilityProvider(FeatureCapability.scanToPay))
          .isAvailable)
        HomePromo(
          icon: IconsaxPlusLinear.scan_barcode,
          title: 'Pay by scanning account details',
          subtitle: 'Point your camera at an account number',
          background: colors.bluePale,
          foreground: colors.blueStrong,
          onTap: openScanToPay,
        ),
    ];

    return AppScaffold(
      centerTitle: false,
      toolbarHeight: 72,
      titleWidget: _HomeIdentityHeader(
        displayName: displayName,
        firstName: firstName,
        imageUrl: profile?.imageUrl,
        onAvatarTap: () => go(AppRoutes.account),
      ),
      activeSection: AppSection.home,
      onSectionSelected: goSection,
      actions: [
        IconButton(
          tooltip: unread > 0
              ? 'Notifications, $unread unread'
              : 'Notifications',
          onPressed: () async {
            await Navigator.of(context).pushNamed(AppRoutes.notifications);
            await ref.read(unreadNotificationCountProvider.notifier).load();
          },
          icon: Badge(
            isLabelVisible: unread > 0,
            label: Text(unread > 99 ? '99+' : '$unread'),
            child: const Icon(IconsaxPlusLinear.notification),
          ),
        ),
        const SizedBox(width: BocSpace.xs),
      ],
      body: RefreshIndicator(
        onRefresh: () async {
          final accountNumber = accountsState.data?.flexAccount?.accountNumber;
          await Future.wait([
            ref.read(userProfileProvider.notifier).load(),
            ref.read(userTierProvider.notifier).load(),
            ref.read(userHomeProvider.notifier).load(),
            ref.read(customerBankAccountsProvider.notifier).load(),
            ref.read(userRestrictionsProvider.notifier).load(),
            ref.read(unreadNotificationCountProvider.notifier).load(),
            if (ref
                    .read(
                      featureAvailabilityProvider(FeatureCapability.transfers),
                    )
                    .isAvailable &&
                ref
                    .read(
                      featureAvailabilityProvider(
                        FeatureCapability.beneficiaries,
                      ),
                    )
                    .isAvailable)
              ref.read(beneficiariesProvider.notifier).load(),
            if (accountNumber != null &&
                ref
                    .read(
                      featureAvailabilityProvider(
                        FeatureCapability.coreAccountHistory,
                      ),
                    )
                    .isAvailable)
              ref
                  .read(
                    coreAccountHistoryProvider((
                      accountNumber: accountNumber,
                      range: CoreHistoryRange.last30Days,
                    )).notifier,
                  )
                  .reload(),
          ]);
          if (accountNumber != null) {
            ref.invalidate(homeFlowSummaryProvider(accountNumber));
          }
          ref.invalidate(savingsPlansProvider(SavingsProductType.smartSave));
          ref.invalidate(savingsPlansProvider(SavingsProductType.fixed));
          ref.invalidate(flexInterestProvider);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            BocSpace.gutter,
            BocSpace.xs,
            BocSpace.gutter,
            BocSpace.lg,
          ).clearOfNav(context),
          children: [
            if (restrictions != null && restrictions.hasAnyRestriction) ...[
              ApiStateCard(
                title: restrictions.isAccountRestricted
                    ? 'Your account is restricted'
                    : 'Transactions are restricted',
                message: restrictionMessage(restrictions),
                tone: ApiStateTone.warning,
              ),
              const SizedBox(height: BocSpace.md),
            ],
            HomeAccountsCarousel(
              key: ValueKey(session?.userId ?? 'signed-out'),
              dataRevision: accountsState.data,
              pages: [
                for (final item in projection.items)
                  HomeAccountCarouselPage(
                    id: item.id,
                    label: item.isFlex
                        ? 'Flex wallet'
                        : item.account!.productName,
                    retainSelectionOnRefresh: item.retainSelectionOnRefresh,
                    child: item.isFlex
                        ? wallet.page
                        : HomeBankAccountCard(
                            account: item.account!,
                            balanceHidden: ref.watch(homeBalanceHiddenProvider),
                            loading: accountsState.isLoading,
                            stale: otherStale,
                            onToggle: () => ref
                                .read(homeBalanceHiddenProvider.notifier)
                                .toggle(),
                            onCopy: () => copyBankAccountNumber(
                              item.account!.accountNumber,
                            ),
                            onOpen:
                                item.account!.hasFullNumber &&
                                    (productDetailsAvailable ||
                                        !accountsState.data!.accounts.any(
                                          (a) =>
                                              a.accountNumber ==
                                              item.account!.accountNumber,
                                        ))
                                ? () => _openHomeAccount(
                                    item.account!.accountNumber,
                                  )
                                : null,
                          ),
                  ),
              ],
            ),
            ...wallet.belowCarousel,
            if (otherNotice != null) ...[
              const SizedBox(height: BocSpace.xs),
              HomeNoticeList(
                notices: [
                  HomeNotice(
                    icon: IconsaxPlusLinear.warning_2,
                    title: otherNotice,
                    tone: ApiStateTone.warning,
                    actionLabel: 'Retry',
                    onTap: () =>
                        ref.read(customerBankAccountsProvider.notifier).load(),
                  ),
                ],
              ),
            ],
            const SizedBox(height: BocSpace.sm),
            LayoutBuilder(
              builder: (context, constraints) {
                final actions = <Widget>[
                  if (ref
                      .watch(
                        featureAvailabilityProvider(
                          FeatureCapability.scanToPay,
                        ),
                      )
                      .isAvailable)
                    QuickAction(
                      icon: IconsaxPlusLinear.scan_barcode,
                      label: 'Scan',
                      semanticLabel: 'Scan to pay',
                      background: colors.flexContainer,
                      foreground: colors.goldStrong,
                      onTap: openScanToPay,
                    ),
                  for (final (icon, label, screen) in const [
                    (IconsaxPlusLinear.add, 'Add money', AppRoutes.addMoney),
                    (IconsaxPlusLinear.send_2, 'Send', AppRoutes.sendHub),
                    (BocIcons.savings, 'Save', AppRoutes.savingsHub),
                    (
                      IconsaxPlusLinear.receipt_item,
                      'Pay',
                      AppRoutes.paymentsHub,
                    ),
                  ])
                    QuickAction(
                      icon: icon,
                      label: label,
                      background: colors.smartSaveContainer,
                      foreground: theme.brightness == Brightness.dark
                          ? colors.textPrimary
                          : BocColors.navy,
                      onTap: () {
                        if (screen == AppRoutes.sendHub &&
                            transfersPaused(context, ref)) {
                          return;
                        }
                        go(screen);
                      },
                    ),
                ];
                if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
                  final width = constraints.maxWidth / 2;
                  return Wrap(
                    runSpacing: BocSpace.sm,
                    children: [
                      for (final action in actions)
                        SizedBox(width: width, child: action),
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final action in actions) Expanded(child: action),
                  ],
                );
              },
            ),
            if (notices.isNotEmpty) ...[
              const SizedBox(height: BocSpace.sm),
              HomeNoticeList(notices: notices),
            ],
            if (walletHasData) ...[
              HomeSendToRow(onNavigate: go),
              HomeSavingsCard(onNavigate: go),
            ],
            HomePromoStrip(promos: promos),
            const SizedBox(height: BocSpace.xs),
            _homeTransactionsSection(
              accountsState.data?.flexAccount?.accountNumber,
            ),
            const SizedBox(height: BocSpace.md),
            const AppVersionLabel(),
          ],
        ),
      ),
    );
  }

  void _openHomeAccount(String number) {
    final session = ref.read(authSessionProvider);
    final data = ref.read(customerBankAccountsProvider).data;
    if (session == null ||
        session.isExpired ||
        data?.linkedAccount(number) == null) {
      return;
    }
    // Recheck projection and membership: the row may have been removed or
    // become ambiguous since its button was built.
    if (!buildHomeAccountCarouselItems(
      data,
    ).items.any((item) => item.account?.accountNumber == number)) {
      return;
    }
    if (data!.accounts.any((a) => a.accountNumber == number) &&
        !ref
            .read(
              featureAvailabilityProvider(
                FeatureCapability.coreAccountActivity,
              ),
            )
            .isAvailable) {
      return;
    }
    go(
      AppRoutes.bankAccountDetail,
      arguments: AppRouteArguments(entityId: number),
    );
  }

  /// Reloads both wallet sources.
  Future<void> _retryWallet() => Future.wait([
    ref.read(customerBankAccountsProvider.notifier).load(),
    ref.read(userHomeProvider.notifier).load(),
  ]);

  /// Wallet hero: the Flex balance beside the User Service funding account.
  ///
  /// Core's Flex account is authoritative once the customer has one; until
  /// then the User Service Flex wallet is shown (see `resolveFlexBalance`).
  ({
    Widget page,
    List<Widget> belowCarousel,
    bool balanceStale,
    bool balanceMissing,
  })
  _homeWalletSection(
    NotifierState<CustomerBankAccountsData> accountsState,
    NotifierState<UserHomeData> homeState,
  ) {
    final flex = resolveFlexBalance(
      core: accountsState.data,
      wallet: homeState.data?.flexWallet,
    );
    bool pending(NotifierState<Object?> state) =>
        state.data == null &&
        (state.isLoading || state.status == ServiceStatus.idle);
    // The handoff never crossfades between sessions or masked and unmasked
    // balances.
    Widget handoff({required bool loading, required Widget child}) =>
        BocSkeletonHandoff(
          identity: (
            ref.watch(authSessionProvider)?.userId,
            ref.watch(homeBalanceHiddenProvider),
          ),
          loading: loading,
          skeleton: const _HomeWalletSkeleton(),
          loadingLabel: 'Loading your wallet',
          animateContent: flex != null,
          child: child,
        );

    if (flex == null) {
      if (pending(accountsState) || pending(homeState)) {
        return (
          page: handoff(loading: true, child: const SizedBox.shrink()),
          belowCarousel: const [],
          balanceStale: false,
          balanceMissing: false,
        );
      }
      final bothFailed = accountsState.data == null && homeState.data == null;
      final card = bothFailed
          ? ApiStateCard(
              title: 'Balance unavailable',
              message: 'We could not load your wallet balance.',
              tone: ApiStateTone.error,
              actionLabel: 'Retry',
              onAction: _retryWallet,
            )
          : const ApiStateCard(
              title: 'Wallet information unavailable',
              message:
                  'Your wallet details are unavailable right now. Refresh '
                  'to try again.',
              tone: ApiStateTone.info,
            );
      return (
        page: handoff(loading: false, child: card),
        belowCarousel: const <Widget>[],
        balanceStale: false,
        balanceMissing: false,
      );
    }

    final source = flex.isCoreAccount ? accountsState : homeState;
    final stale = source.isError;
    // Core listed the account but returned no balance for it.
    final missing =
        !stale && flex.availableBalance == null && !source.isLoading;
    return (
      page: handoff(
        loading: false,
        child: _flexWalletCard(flex, loading: source.isLoading, stale: stale),
      ),
      belowCarousel: [
        if (flex.frozenAccountNumber case final frozen?)
          FrozenAccountBanner.flex(
            frozen,
            onUnfreeze: (number) => openUnfreezeFlow(context, ref, number),
          ),
      ],
      balanceStale: stale,
      balanceMissing: missing,
    );
  }

  Widget _flexWalletCard(
    FlexBalance flex, {
    required bool loading,
    required bool stale,
  }) {
    final hidden = ref.watch(homeBalanceHiddenProvider);
    final available = formatApiAmount(flex.availableBalance, currency: 'NGN');
    // The customer's funding account number and bank, shown whenever the
    // User Service returns them.
    final funding = ref.watch(userHomeProvider).data?.dedicatedVirtualAccount;
    String? present(String? value) {
      final text = value?.trim() ?? '';
      return text.isEmpty ? null : text;
    }

    final historyAvailable = ref
        .watch(
          featureAvailabilityProvider(FeatureCapability.coreAccountHistory),
        )
        .isAvailable;
    final flexNumber = ref
        .watch(customerBankAccountsProvider)
        .data
        ?.flexAccount
        ?.accountNumber;
    final summary = historyAvailable && flexNumber != null
        ? ref.watch(homeFlowSummaryProvider(flexNumber)).value
        : null;

    final accountNumber = present(funding?.accountNumber);
    final bankName = accountNumber == null ? null : present(funding?.bankName);
    final accountName = accountNumber == null
        ? null
        : present(funding?.accountName);

    return BalanceCard(
      label: 'Flex wallet balance',
      goldTreatment: ref.watch(userTierProvider).data?.currentTier == 3,
      balance: available,
      hidden: hidden,
      onToggle: () => ref.read(homeBalanceHiddenProvider.notifier).toggle(),
      accountNumber: accountNumber,
      accountName: accountName,
      bankName: bankName,
      onCopyAccountNumber: accountNumber == null || funding == null
          ? null
          : () => copyFundingAccountNumber(funding),
      tier: ref.watch(userTierProvider).data?.currentTier,
      loading: loading,
      note: stale ? 'Last known balance' : null,
      frozenLabel: flex.isFrozen ? 'Boc Flex account frozen' : null,
      summary: summary,
    );
  }

  static const _loadingTransactions = 'Loading your transactions';

  Widget _homeTransactionsSection(String? accountNumber) {
    final colors = context.bocColors;
    final theme = Theme.of(context);
    final available = ref
        .watch(
          featureAvailabilityProvider(FeatureCapability.coreAccountHistory),
        )
        .isAvailable;
    final key = accountNumber == null
        ? null
        : (accountNumber: accountNumber, range: CoreHistoryRange.last30Days);
    final state = available && key != null
        ? ref.watch(coreAccountHistoryProvider(key))
        : null;
    final history = state?.data;
    final canSeeAll =
        history?.rows.isNotEmpty == true &&
        ref
            .watch(
              featureAvailabilityProvider(
                FeatureCapability.coreAccountActivity,
              ),
            )
            .isAvailable;
    final hidden = ref.watch(homeBalanceHiddenProvider);
    final accountsLoading = ref.watch(customerBankAccountsProvider).isLoading;

    // First load without rows shows the skeleton; a refresh keeps the rows.
    var loading = false;
    final Widget body;
    if (!available) {
      body = const ApiStateCard(
        title: 'Transactions unavailable',
        message: 'Transaction history is not available right now.',
        tone: ApiStateTone.info,
      );
    } else if (accountNumber == null) {
      loading = accountsLoading;
      body = const _HomeTransactionsEmpty(
        message:
            'Your transactions will appear when your Flex account is ready.',
      );
    } else if (history == null && state!.isError) {
      body = ApiStateCard(
        title: 'Transactions unavailable',
        message: state.message ?? "We couldn't load your transactions.",
        tone: ApiStateTone.warning,
        actionLabel: 'Retry',
        onAction: () => ref.invalidate(coreAccountHistoryProvider(key!)),
      );
    } else if (history == null) {
      loading = true;
      body = const SizedBox.shrink();
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (history.failure != null) ...[
            ApiStateCard(
              title: 'Refresh failed',
              message: history.failure!,
              tone: ApiStateTone.warning,
              actionLabel: 'Retry',
              onAction: () =>
                  ref.read(coreAccountHistoryProvider(key!).notifier).reload(),
            ),
            const SizedBox(height: BocSpace.sm),
          ],
          if (history.rows.isEmpty && history.failure == null)
            const _HomeTransactionsEmpty(
              message:
                  'Your Flex transactions from the last 30 days will appear here.',
            )
          else if (history.rows.isNotEmpty)
            SurfaceCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final (index, row) in history.rows.take(4).indexed) ...[
                    if (_startsDay(history.rows, index))
                      Semantics(
                        header: true,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            BocSpace.md,
                            BocSpace.sm,
                            BocSpace.md,
                            BocSpace.xs,
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _dayLabel(row.date),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      Divider(
                        height: 1,
                        indent: BocSpace.md,
                        endIndent: BocSpace.md,
                        color: colors.border,
                      ),
                    _HomeTransactionRow(
                      row: row,
                      hidden: hidden,
                      accountNumber: accountNumber,
                    ),
                  ],
                ],
              ),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'Recent transactions',
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ),
            if (canSeeAll)
              TextButton(
                onPressed: () => go(AppRoutes.flexStatement),
                child: const Text('See all'),
              ),
          ],
        ),
        const SizedBox(height: BocSpace.xxs),
        BocSkeletonHandoff(
          identity: (
            ref.watch(authSessionProvider)?.userId,
            accountNumber,
            CoreHistoryRange.last30Days,
            hidden,
          ),
          loading: loading,
          skeleton: const ListRowsSkeleton(label: _loadingTransactions),
          loadingLabel: _loadingTransactions,
          animateContent: history?.rows.isNotEmpty == true,
          child: body,
        ),
      ],
    );
  }

  static DateTime? _localDay(DateTime? date) {
    final local = date?.toLocal();
    return local == null ? null : DateTime(local.year, local.month, local.day);
  }

  /// True when the row opens a new local calendar day (or is the first).
  static bool _startsDay(List<CoreAccountTransaction> rows, int index) =>
      index == 0 ||
      _localDay(rows[index].date) != _localDay(rows[index - 1].date);

  static String _dayLabel(DateTime? date) {
    final day = _localDay(date);
    if (day == null) return 'Date unavailable';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (day == today) return 'Today';
    if (day == DateTime(today.year, today.month, today.day - 1)) {
      return 'Yesterday';
    }
    return DateFormat('d MMM').format(day);
  }

  /// Whatever account details the User Service returned, as lines appended
  /// to a funding status card; empty when it returned none.
  String _virtualAccountDetails(DedicatedVirtualAccountData account) {
    String? present(String? value) {
      final text = value?.trim() ?? '';
      return text.isEmpty ? null : text;
    }

    final lines = [
      if (present(account.accountNumber) case final number?)
        'Account number: $number',
      if (present(account.bankName) case final bank?) 'Bank: $bank',
      if (present(account.accountName) case final name?) 'Account name: $name',
    ];
    return lines.isEmpty ? '' : '\n\n${lines.join('\n')}';
  }

  Widget dedicatedVirtualAccountCard(DedicatedVirtualAccountData? account) {
    Future<void> refresh() => ref.read(userHomeProvider.notifier).load();

    if (account == null) {
      return const ApiStateCard(
        title: 'Funding information unavailable',
        message: 'Your bank-transfer details are unavailable right now.',
        tone: ApiStateTone.info,
      );
    }

    switch (account.status) {
      case DedicatedVirtualAccountStatus.available:
        if (!account.canDisplayDetails) {
          return ApiStateCard(
            title: 'Funding account incomplete',
            message:
                'We could not confirm complete bank-transfer details. '
                'Refresh to try again.${_virtualAccountDetails(account)}',
            tone: ApiStateTone.warning,
            actionLabel: 'Refresh',
            onAction: refresh,
          );
        }
        return _availableVirtualAccountCard(account);

      case DedicatedVirtualAccountStatus.pending:
        return ApiStateCard(
          title: 'Funding account is being set up',
          message:
              'Your bank-transfer account is being set up. Refresh to check '
              'its status.${_virtualAccountDetails(account)}',
          tone: ApiStateTone.info,
          actionLabel: 'Refresh',
          onAction: refresh,
        );

      case DedicatedVirtualAccountStatus.failed:
        return ApiStateCard(
          title: 'Funding account setup failed',
          message:
              '${account.failureReason ?? 'We could not create your dedicated '
                      'account for bank transfers.'}'
              '${_virtualAccountDetails(account)}',
          tone: ApiStateTone.error,
          actionLabel: 'Refresh',
          onAction: refresh,
        );

      case DedicatedVirtualAccountStatus.notRequested:
        // No create/request operation is published, so there is no action.
        return ApiStateCard(
          title: 'Funding account not set up',
          message:
              'A dedicated account for bank transfers has not been requested '
              'for your profile yet.${_virtualAccountDetails(account)}',
          tone: ApiStateTone.blocked,
        );

      case DedicatedVirtualAccountStatus.unknown:
        apiLogger.w({
          'event': 'UNKNOWN_DVA_STATUS',
          'status': account.rawStatus,
        });
        return ApiStateCard(
          title: 'Funding account status unavailable',
          message:
              'We could not confirm the status of your funding account. '
              'Refresh to try again.',
          tone: ApiStateTone.warning,
          actionLabel: 'Refresh',
          onAction: refresh,
        );
    }
  }

  Widget _availableVirtualAccountCard(DedicatedVirtualAccountData account) {
    final accountNumber = account.accountNumber!.trim();
    final currentHome = ref.watch(userHomeProvider);
    final canCopy =
        currentHome.isDone &&
        ref.watch(authSessionProvider) != null &&
        account.canDisplayDetails;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const RoundedIcon(
                icon: IconsaxPlusLinear.bank,
                color: BocColors.blue,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Fund by bank transfer',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Transfer to this account to top up your wallet.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (account.bankName != null)
            ReceiptRow(label: 'Bank', value: account.bankName!),
          // The virtual account number is intended for the customer to copy,
          // so it is deliberately shown in full rather than masked.
          ReceiptRow(label: 'Account number', value: accountNumber),
          if (account.accountName != null)
            ReceiptRow(label: 'Account name', value: account.accountName!),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: !canCopy
                  ? null
                  : () async {
                      final current = ref.read(userHomeProvider);
                      final session = ref.read(authSessionProvider);
                      if (session == null ||
                          session.isExpired ||
                          !current.isDone ||
                          current.data?.dedicatedVirtualAccount != account) {
                        return;
                      }
                      await Clipboard.setData(
                        ClipboardData(text: accountNumber),
                      );
                      if (mounted && ref.read(authSessionProvider) == session) {
                        showSuccessMessage('Account number copied.');
                      }
                    },
              icon: const Icon(IconsaxPlusLinear.copy, size: 18),
              label: const Text('Copy account number'),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeIdentityHeader extends StatelessWidget {
  const _HomeIdentityHeader({
    required this.displayName,
    required this.firstName,
    required this.imageUrl,
    required this.onAvatarTap,
  });

  final String displayName;
  final String firstName;
  final String? imageUrl;
  final VoidCallback onAvatarTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.bocColors;

    return Row(
      children: [
        Tooltip(
          message: 'Open account',
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onAvatarTap,
            child: ProfileAvatar(
              displayName: displayName,
              imageUrl: imageUrl,
              radius: 24,
            ),
          ),
        ),
        const SizedBox(width: BocSpace.sm),
        Expanded(
          child: Semantics(
            header: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  timeBasedGreeting(DateTime.now()),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                Text(
                  firstName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Laid out on the wallet card's frame: its corner radius, insets and 48 dp
/// rows, so the handoff to `BalanceCard` keeps the slot's shape. The handoff
/// owns the loading announcement.
class _HomeWalletSkeleton extends StatelessWidget {
  const _HomeWalletSkeleton();

  @override
  Widget build(BuildContext context) {
    const base = BocColors.navy2;
    const highlight = Color(0xFF435B75);
    Widget row(double width, double height) => SizedBox(
      height: BocSpace.minTouch,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: AppShimmerBlock(
          width: width,
          height: height,
          baseColor: base,
          highlightColor: highlight,
        ),
      ),
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        BocSpace.md,
        BocSpace.xs,
        BocSpace.md,
        BocSpace.md,
      ),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [BocColors.navy2, BocColors.navy],
        ),
        borderRadius: BorderRadius.circular(BocRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          row(130, 16),
          row(225, 34),
          row(155, 14),
          const AppShimmerBlock(
            width: 200,
            height: 14,
            baseColor: base,
            highlightColor: highlight,
          ),
        ],
      ),
    );
  }
}

class _HomeTransactionsEmpty extends StatelessWidget {
  const _HomeTransactionsEmpty({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final theme = Theme.of(context);
    return SurfaceCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.smartSaveContainer,
              borderRadius: BorderRadius.circular(BocRadius.sm),
            ),
            child: SizedBox.square(
              dimension: 40,
              child: Icon(
                IconsaxPlusLinear.receipt_item,
                color: colors.smartSaveAccent,
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: BocSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('No transactions yet', style: theme.textTheme.titleSmall),
                const SizedBox(height: BocSpace.xxs),
                Text(message, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeTransactionRow extends StatelessWidget {
  const _HomeTransactionRow({
    required this.row,
    required this.hidden,
    this.accountNumber,
  });

  final CoreAccountTransaction row;
  final bool hidden;
  final String? accountNumber;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final theme = Theme.of(context);
    final credit = row.type == CoreTransactionType.credit;
    final formatted = formatApiAmount(row.amount, currency: 'NGN');
    final amount = hidden
        ? '₦ ••••••'
        : formatted == null
        ? 'Unavailable'
        : '${credit ? '+' : '−'}$formatted';
    final date = row.date == null
        ? 'Date unavailable'
        : DateFormat('h:mm a').format(row.date!.toLocal());
    final kind = classifyTransaction(row.narration, reversed: row.reversed);
    final (icon, tile, tileInk) = switch (kind) {
      HomeTransactionKind.charge => (
        IconsaxPlusLinear.receipt_minus,
        colors.warningContainer,
        colors.warningText,
      ),
      HomeTransactionKind.interest => (
        IconsaxPlusLinear.percentage_circle,
        colors.flexContainer,
        colors.flexAccent,
      ),
      _ => (
        switch (kind) {
          HomeTransactionKind.transfer =>
            IconsaxPlusLinear.arrow_swap_horizontal,
          HomeTransactionKind.airtime => IconsaxPlusLinear.mobile,
          HomeTransactionKind.data => IconsaxPlusLinear.wifi,
          HomeTransactionKind.bill => IconsaxPlusLinear.flash_1,
          HomeTransactionKind.reversal => IconsaxPlusLinear.rotate_left,
          _ =>
            credit
                ? IconsaxPlusLinear.arrow_down_1
                : IconsaxPlusLinear.arrow_up,
        },
        credit ? colors.successContainer : colors.errorContainer,
        credit ? colors.successText : colors.errorText,
      ),
    };
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: () => showCoreTransactionDetailSheet(
            context,
            row,
            hidden: hidden,
            accountNumber: accountNumber,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: BocSpace.md,
              vertical: BocSpace.sm,
            ),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: tile,
                    borderRadius: BorderRadius.circular(BocRadius.sm),
                  ),
                  child: SizedBox.square(
                    dimension: 40,
                    child: Icon(icon, color: tileInk, size: 20),
                  ),
                ),
                const SizedBox(width: BocSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cleanNarration(row.narration ?? 'Transaction'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              date,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          if (row.reversed) ...[
                            const SizedBox(width: BocSpace.xs),
                            const CoreReversedIndicator(),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: BocSpace.xs),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.34,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      amount,
                      style: theme.textTheme.titleSmall?.figures.copyWith(
                        color: credit ? colors.successText : colors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What a restriction means for the customer, with the reason when given.
String restrictionMessage(UserRestrictionsData r) {
  final locked = r.lockedUntil;
  final base = r.isAccountRestricted
      ? switch (r.accountStatus) {
          'locked' when locked != null =>
            'Your account is locked until '
                '${DateFormat('d MMM, h:mm a').format(locked)}.',
          'locked' => 'Your account is locked.',
          'suspended' => 'Your account is suspended.',
          'deactivated' => 'Your account is deactivated.',
          _ => 'Your account is not active.',
        }
      : switch (r.transactionStatus) {
          'pnd' =>
            'Debits are paused on your account. You can still receive money.',
          _ => 'You cannot make transactions right now.',
        };
  final reason = r.isAccountRestricted ? r.accountReason : r.transactionReason;
  final detail = reason == null || reason.trim().isEmpty ? '' : ' $reason';
  return '$base$detail Contact support if you need help.';
}
