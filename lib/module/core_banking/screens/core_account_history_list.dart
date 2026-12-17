import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../../../app/theme.dart';
import '../../../utils/utils.dart';
import '../../app_flow/app_ui.dart';
import '../../home/provider/home_provider.dart';
import '../../onboarding/provider/auth_session_provider.dart';
import '../model/core_account_transactions.dart';
import '../provider/core_account_activity_providers.dart';
import 'core_transaction_detail_sheet.dart';
import 'paged_rows_footer.dart';

/// One Core account's transactions: range chips, rows and the Show more
/// footer. Meant for a ListView's children, so it has no scroll of its own.
class CoreAccountHistoryList extends ConsumerStatefulWidget {
  const CoreAccountHistoryList({
    super.key,
    required this.accountNumber,
    this.onRangeChanged,
  });

  final String accountNumber;

  /// Told the range being shown, so a pull-to-refresh can reload that range.
  final ValueChanged<CoreHistoryRange>? onRangeChanged;

  @override
  ConsumerState<CoreAccountHistoryList> createState() =>
      _CoreAccountHistoryListState();
}

class _CoreAccountHistoryListState
    extends ConsumerState<CoreAccountHistoryList> {
  CoreHistoryRange _range = CoreHistoryRange.last30Days;

  @override
  Widget build(BuildContext context) {
    final key = (accountNumber: widget.accountNumber, range: _range);
    final state = ref.watch(coreAccountHistoryProvider(key));
    final history = state.data;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Transactions',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: BocSpace.xxs),
        Text(
          'Activity on this account',
          style: theme.textTheme.bodySmall?.copyWith(
            color: context.bocColors.textSecondary,
          ),
        ),
        const SizedBox(height: BocSpace.sm),
        BocSegmentedControl<CoreHistoryRange>(
          segments: const [
            (value: CoreHistoryRange.last7Days, label: '7 days'),
            (value: CoreHistoryRange.last30Days, label: '30 days'),
            (value: CoreHistoryRange.last60Days, label: '60 days'),
          ],
          selected: _range,
          onChanged: (next) {
            setState(() => _range = next);
            widget.onRangeChanged?.call(_range);
          },
        ),
        const SizedBox(height: BocSpace.md),
        BocSkeletonHandoff(
          // A new account, range, session or privacy state never fades
          // between unrelated rows.
          identity: (
            ref.watch(authSessionProvider)?.userId,
            key,
            ref.watch(homeBalanceHiddenProvider),
          ),
          loading: history == null && !state.isError,
          skeleton: const _HistorySkeleton(),
          loadingLabel: 'Loading your transactions',
          // Only rows fade in; the empty and error cards appear at once.
          animateContent: history != null && history.rows.isNotEmpty,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (history == null)
                ApiStateCard(
                  title: 'Transactions unavailable',
                  message:
                      state.message ?? "We couldn't load your transactions.",
                  tone: ApiStateTone.error,
                  actionLabel: 'Retry',
                  onAction: () =>
                      ref.invalidate(coreAccountHistoryProvider(key)),
                )
              else if (history.rows.isEmpty)
                const ApiStateCard(
                  title: 'Transactions',
                  message: 'No transactions in this period.',
                  tone: ApiStateTone.info,
                )
              else ...[
                _HistoryCard(
                  rows: [for (final row in history.rows) _historyRow(row)],
                ),
                PagedRowsFooter(
                  rows: history,
                  onShowMore: () => ref
                      .read(coreAccountHistoryProvider(key).notifier)
                      .loadMore(),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _historyRow(CoreAccountTransaction row) {
    final credit = row.type == CoreTransactionType.credit;
    final sign = credit ? '+' : '-';
    final amount = formatApiAmount(row.amount, currency: 'NGN');
    final hidden = ref.watch(homeBalanceHiddenProvider);
    final colors = context.bocColors;
    final theme = Theme.of(context);
    final accent = credit ? colors.successText : colors.info;
    final iconBackground = credit
        ? colors.successContainer
        : colors.infoContainer;
    final displayAmount = switch (amount) {
      _ when hidden => '₦ ••••••',
      null => 'Unavailable',
      final value => '$sign$value',
    };
    final date = row.date == null
        ? 'Date unavailable'
        : DateFormat('d MMM yyyy · h:mm a').format(row.date!.toLocal());
    return InkWell(
      onTap: () => showCoreTransactionDetailSheet(
        context,
        row,
        hidden: ref.read(homeBalanceHiddenProvider),
        accountNumber: widget.accountNumber,
      ),
      child: _HistoryRowFrame(
        icon: DecoratedBox(
          decoration: BoxDecoration(
            color: iconBackground,
            borderRadius: BorderRadius.circular(BocRadius.sm),
          ),
          child: Icon(
            credit
                ? IconsaxPlusLinear.arrow_down_1
                : IconsaxPlusLinear.arrow_up,
            color: accent,
            size: 20,
          ),
        ),
        title: Text(
          row.narration ?? (credit ? 'Money received' : 'Money sent'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: _HistoryRowFrame.titleStyle(theme),
        ),
        date: Row(
          children: [
            Flexible(
              child: Text(
                date,
                maxLines: 2,
                style: _HistoryRowFrame.dateStyle(
                  theme,
                )?.copyWith(color: colors.textSecondary),
              ),
            ),
            if (row.reversed) ...[
              const SizedBox(width: BocSpace.xs),
              const CoreReversedIndicator(),
            ],
          ],
        ),
        amount: Text(
          displayAmount,
          textAlign: TextAlign.end,
          style: _HistoryRowFrame.amountStyle(theme)?.copyWith(
            color: credit && !row.reversed
                ? colors.successText
                : colors.textPrimary,
          ),
        ),
        chevron: Icon(
          IconsaxPlusLinear.arrow_right_3,
          size: _HistoryRowFrame.chevronSize,
          color: colors.textTertiary,
        ),
      ),
    );
  }
}

/// The history card: rows on one surface with dividers between them.
class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: SurfaceCard(
      padding: const EdgeInsets.symmetric(
        horizontal: BocSpace.md,
        vertical: BocSpace.xxs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < rows.length; index++) ...[
            if (index > 0) Divider(color: context.bocColors.border, height: 1),
            rows[index],
          ],
        ],
      ),
    ),
  );
}

/// One history row's layout and text roles, shared by the loading rows so
/// the handoff keeps the card's shape.
class _HistoryRowFrame extends StatelessWidget {
  const _HistoryRowFrame({
    required this.icon,
    required this.title,
    required this.date,
    required this.amount,
    required this.chevron,
  });

  static const iconSize = 40.0;
  static const chevronSize = 16.0;

  static TextStyle? titleStyle(ThemeData theme) =>
      theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600);
  static TextStyle? dateStyle(ThemeData theme) => theme.textTheme.bodySmall;
  static TextStyle? amountStyle(ThemeData theme) =>
      theme.textTheme.titleSmall?.figures.copyWith(fontWeight: FontWeight.w700);

  final Widget icon;
  final Widget title;
  final Widget date;
  final Widget amount;
  final Widget chevron;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: BocSpace.md),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox.square(dimension: iconSize, child: icon),
        const SizedBox(width: BocSpace.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title,
              const SizedBox(height: BocSpace.xxs),
              date,
            ],
          ),
        ),
        const SizedBox(width: BocSpace.xs),
        Expanded(child: amount),
        const SizedBox(width: BocSpace.xxs),
        chevron,
      ],
    ),
  );
}

/// Dated rows while the first page of a range loads. The handoff around it
/// owns the loading announcement.
class _HistorySkeleton extends StatelessWidget {
  const _HistorySkeleton();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _HistoryCard(
      rows: [
        for (var i = 0; i < 4; i++)
          _HistoryRowFrame(
            icon: const AppShimmerBlock(
              width: _HistoryRowFrame.iconSize,
              height: _HistoryRowFrame.iconSize,
              radius: BocRadius.sm,
            ),
            title: AppShimmerLine(
              style: _HistoryRowFrame.titleStyle(theme),
              width: 140,
            ),
            date: AppShimmerLine(
              style: _HistoryRowFrame.dateStyle(theme),
              width: 112,
            ),
            amount: AppShimmerLine(
              style: _HistoryRowFrame.amountStyle(theme),
              width: 72,
              alignment: AlignmentDirectional.centerEnd,
            ),
            chevron: const SizedBox(width: _HistoryRowFrame.chevronSize),
          ),
      ],
    );
  }
}
