import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:share_plus/share_plus.dart';

import '../../../app/app_router.dart';
import '../../../app/feature_capability.dart';
import '../../../app/route_arguments.dart';
import '../../../app/services.dart';
import '../../../app/theme.dart';
import '../../../utils/utils.dart';
import '../../app_flow/app_ui.dart';
import '../../app_flow/flow_page.dart';
import '../../home/provider/home_provider.dart';
import '../model/core_account_summary.dart';
import '../model/core_account_transactions.dart' show CoreHistoryRange;
import '../model/customer_bank_account_models.dart';
import '../provider/core_account_activity_providers.dart';
import '../provider/core_account_providers.dart';
import 'account_status_pill.dart';
import 'bank_account_actions.dart';
import 'bank_account_copy.dart';
import 'core_account_history_list.dart';
import 'core_flow_widgets.dart';

/// One Core account's live summary and shortcuts. Opened with the account
/// number as the route's `entityId` (a product account or a linked BOCTrust
/// account), or for the Flex account.
class BankAccountDetailScreen extends ConsumerStatefulWidget {
  const BankAccountDetailScreen({super.key}) : _flex = false;

  /// The customer's Core Flex account.
  const BankAccountDetailScreen.flex({super.key}) : _flex = true;

  final bool _flex;

  @override
  ConsumerState<BankAccountDetailScreen> createState() =>
      _BankAccountDetailScreenState();
}

class _BankAccountDetailScreenState
    extends FlowPageState<BankAccountDetailScreen> {
  CoreHistoryRange _range = CoreHistoryRange.last30Days;

  /// Anchors the share sheet's popover on tablets.
  final _actionsKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // The Flex account's number, and whether an opened number is linked,
    // come from the account list.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (widget._flex || routeArguments.entityId != null)) {
        ref.read(customerBankAccountsProvider.notifier).ensureLoaded();
      }
    });
  }

  String? get _accountNumber => widget._flex
      ? ref.watch(customerBankAccountsProvider).data?.flexAccount?.accountNumber
      : routeArguments.entityId;

  bool _available(FeatureCapability capability) =>
      ref.watch(featureAvailabilityProvider(capability)).isAvailable;

  @override
  Widget build(BuildContext context) {
    final accountsState = ref.watch(customerBankAccountsProvider);
    final accountsData = accountsState.data;
    final number = _accountNumber;
    final product = accountsData?.accounts
        .where((a) => a.accountNumber == number)
        .firstOrNull;
    // A linked account is never one of the customer's product accounts.
    final linkedAccount = number == null || widget._flex || product != null
        ? null
        : accountsData?.linkedAccount(number);
    final linked = linkedAccount != null;

    // A linked account's page always opens from the list alone; only its
    // Core reads are gated.
    if (!linked && !_available(FeatureCapability.coreAccountActivity)) {
      return popScope(
        unavailablePage(
          const UnavailableDestination(
            title: 'Account',
            heading: 'Unavailable',
            message: 'Account details are not available yet.',
            section: AppSection.save,
            capability: FeatureCapability.coreAccountActivity,
          ),
        ),
      );
    }
    final summaryAvailable =
        !linked || _available(FeatureCapability.linkedAccountActivity);
    final historyAvailable = linked
        ? summaryAvailable
        : _available(FeatureCapability.coreAccountHistory);
    final summary = number == null || !summaryAvailable
        ? null
        : ref.watch(coreAccountSummaryProvider(number));
    final summaryData = switch (summary) {
      AsyncData(:final value) => value.data,
      _ => null,
    };
    final summaryFailed =
        (summary is AsyncData<NotifierState<CoreAccountSummary>> &&
            summaryData == null) ||
        (summary?.hasError ?? false);
    final title = widget._flex
        ? 'Boc Flex Savings'
        : product?.productName ??
              linkedAccount?.productName ??
              summaryData?.product ??
              'Account $number';

    return popScope(
      AppScaffold(
        title: 'Account',
        activeSection: AppSection.save,
        onBack: back,
        onSectionSelected: goSection,
        body: RefreshIndicator(
          onRefresh: () => number == null
              ? Future<void>.value()
              : _refresh(
                  number,
                  summary: summaryAvailable,
                  history: historyAvailable,
                  linked: linked,
                  // The list balance is the one shown; wait for it.
                  awaitList: summaryFailed || !summaryAvailable,
                ),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              BocSpace.gutter,
              BocSpace.xxs,
              BocSpace.gutter,
              BocSpace.lg,
            ).clearOfNav(context),
            children: [
              if (number == null)
                const ApiStateCard(
                  title: 'Account unavailable',
                  message: "This account isn't available.",
                  tone: ApiStateTone.info,
                )
              else if (summaryData != null)
                _accountCard(
                  title: title,
                  status: summaryData.status,
                  number: number,
                  openedOn: linkedAccount?.openedOn,
                  balanceLabel: 'Ledger balance',
                  balance: summaryData.ledgerBalance,
                )
              else if (linkedAccount != null)
                _accountCard(
                  title: title,
                  status: linkedAccount.coreStatus,
                  number: number,
                  openedOn: linkedAccount.openedOn,
                  balanceLabel: 'Balance',
                  balance: linkedAccount.balance,
                  summaryFailed: summaryFailed,
                  stale:
                      (accountsData?.existingAccountsStale ?? false) ||
                      accountsState.isError,
                  onRetry: () {
                    ref.invalidate(coreAccountSummaryProvider(number));
                    unawaited(
                      ref.read(customerBankAccountsProvider.notifier).load(),
                    );
                  },
                )
              else
                switch (summary) {
                  AsyncData(:final value) => ApiStateCard(
                    title: 'Account unavailable',
                    message: value.statusCode == 404
                        ? "This account isn't available."
                        : value.message ?? "We couldn't load this account.",
                    tone: ApiStateTone.error,
                    actionLabel: 'Retry',
                    onAction: () =>
                        ref.invalidate(coreAccountSummaryProvider(number)),
                  ),
                  _ => const ApiLoadingSection(label: 'Loading your account'),
                },
              if (number != null)
                ..._actionRow(
                  number,
                  linked: linked,
                  accountName: summaryData?.name,
                  closed:
                      (summaryData?.status ??
                          linkedAccount?.coreStatus ??
                          product?.status) ==
                      CoreAccountStatus.closed,
                ),
              const SizedBox(height: BocSpace.sectionGap),
              if (historyAvailable && number != null)
                CoreAccountHistoryList(
                  key: ValueKey(number),
                  accountNumber: number,
                  onRangeChanged: (range) => _range = range,
                )
              else
                const ApiStateCard(
                  title: 'Transactions',
                  message: "Transaction history isn't available yet.",
                  tone: ApiStateTone.info,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _refresh(
    String number, {
    required bool summary,
    required bool history,
    required bool linked,
    required bool awaitList,
  }) async {
    final list = linked
        ? ref.read(customerBankAccountsProvider.notifier).load()
        : null;
    if (list != null && !awaitList) unawaited(list);
    await Future.wait([
      if (summary) ref.refresh(coreAccountSummaryProvider(number).future),
      if (history)
        ref
            .read(
              coreAccountHistoryProvider((
                accountNumber: number,
                range: _range,
              )).notifier,
            )
            .reload(),
      if (list != null && awaitList) list,
    ]);
  }

  /// The account's shortcuts, each behind its own capability.
  List<Widget> _actionRow(
    String number, {
    required bool linked,
    required String? accountName,
    required bool closed,
  }) {
    final funding = ref.watch(userHomeProvider).data?.dedicatedVirtualAccount;
    final shareName = _present(accountName) ?? _present(funding?.accountName);
    final bankName =
        _present(funding?.bankName) ?? 'BocTrust Microfinance Bank';
    final actions = <BankAccountAction>[
      // Moving money into one of the customer's own product accounts is
      // refused by the transfer screen, so only linked accounts offer it.
      if (linked && !closed && _available(FeatureCapability.boctrustTransfers))
        (
          icon: IconsaxPlusLinear.arrow_down,
          label: 'Move money here',
          onTap: () {
            if (transfersPaused(context, ref)) return;
            // Number only: a supplied name would skip the name check.
            go(
              AppRoutes.sendBeneficiary,
              arguments: AppRouteArguments(entityId: number),
            );
          },
        ),
      if (shareName != null)
        (
          icon: IconsaxPlusLinear.share,
          label: 'Share',
          onTap: () => _share('$shareName\n$bankName\n$number'),
        ),
      if (!closed &&
          _available(
            linked
                ? FeatureCapability.linkedAccountStatement
                : FeatureCapability.accountStatement,
          ))
        (
          icon: IconsaxPlusLinear.document_text,
          label: 'Statement',
          onTap: () => go(
            AppRoutes.accountStatement,
            arguments: AppRouteArguments(entityId: number),
          ),
        ),
      if (_available(
        linked
            ? FeatureCapability.linkedAccountFreeze
            : FeatureCapability.freezeAccount,
      ))
        (
          icon: IconsaxPlusLinear.lock,
          label: 'Freeze',
          onTap: () => go(AppRoutes.accountFreeze),
        ),
    ];
    if (actions.isEmpty) return const [];
    return [
      const SizedBox(height: BocSpace.md),
      BankAccountActions(key: _actionsKey, actions: actions),
    ];
  }

  static String? _present(String? value) {
    final text = value?.trim() ?? '';
    return text.isEmpty ? null : text;
  }

  Future<void> _share(String text) async {
    final box = _actionsKey.currentContext?.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: text,
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (mounted) showErrorMessage("Couldn't share your account details.");
    }
  }

  Widget _accountCard({
    required String title,
    required CoreAccountStatus status,
    required String number,
    required DateTime? openedOn,
    required String balanceLabel,
    required String? balance,
    bool summaryFailed = false,
    bool stale = false,
    VoidCallback? onRetry,
  }) {
    final hidden = ref.watch(homeBalanceHiddenProvider);
    final colors = context.bocColors;
    final theme = Theme.of(context);
    final noteColor = apiToneColor(context, ApiStateTone.warning);
    final amount = formatApiAmount(balance, currency: 'NGN');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(BocSpace.md),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(BocRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.infoContainer,
                  borderRadius: BorderRadius.circular(BocRadius.sm),
                ),
                child: Icon(
                  IconsaxPlusLinear.bank,
                  color: colors.info,
                  size: 21,
                ),
              ),
              const SizedBox(width: BocSpace.sm),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              AccountStatusPill(status),
            ],
          ),
          const SizedBox(height: BocSpace.xs),
          Row(
            children: [
              Expanded(
                child: Text(
                  number,
                  style: theme.textTheme.bodyLarge
                      ?.copyWith(color: colors.textPrimary)
                      .figures,
                ),
              ),
              IconButton(
                tooltip: 'Copy account number',
                onPressed: () => copyBankAccountNumber(number),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: SvgPicture.asset(
                  'assets/svg/copy.svg',
                  width: 18,
                  height: 18,
                  semanticsLabel: 'Copy account number',
                ),
              ),
            ],
          ),
          if (openedOn != null)
            Text(
              'Opened ${DateFormat('d MMM yyyy').format(openedOn)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.textSecondary,
              ),
            ),
          const SizedBox(height: BocSpace.md),
          Divider(color: colors.border, height: 1),
          const SizedBox(height: BocSpace.md),
          Text(
            balanceLabel,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: BocSpace.xxs),
          BocMoneyText(
            amount ?? 'Unavailable',
            hidden: hidden && amount != null,
            semanticsLabel: balanceLabel,
          ),
          if (summaryFailed)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  "We couldn't load the latest balance.",
                  style: theme.textTheme.bodySmall?.copyWith(color: noteColor),
                ),
                TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(
                    foregroundColor: noteColor,
                    minimumSize: const Size(48, 48),
                  ),
                  child: const Text('Retry'),
                ),
              ],
            ),
          if (stale) ...[
            const SizedBox(height: BocSpace.xxs),
            Text(
              'Balances may be out of date.',
              style: theme.textTheme.bodySmall?.copyWith(color: noteColor),
            ),
          ],
        ],
      ),
    );
  }
}
