import 'package:flutter/material.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../../../app/theme.dart';
import '../../app_flow/app_ui.dart';
import '../model/savings_plan_models.dart';
import '../model/savings_plan_progress.dart';
import 'savings_progress_indicator.dart';

/// The plan's headline: status, balance, rate and progress on its product tint.
class SavingsPlanHero extends StatelessWidget {
  const SavingsPlanHero({
    required this.plan,
    required this.hidden,
    required this.status,
    required this.amount,
    required this.accent,
    required this.container,
    required this.icon,
    required this.onDeposit,
    this.rate,
    this.targetAmounts,
    super.key,
  });

  /// Read for its target progress and maturity countdown.
  final SavingsPlan plan;

  /// Balances are hidden: no financial bar, percentage or amounts.
  final bool hidden;
  final String status;
  final String amount;
  final Color accent;
  final Color container;
  final IconData icon;
  final VoidCallback onDeposit;
  final String? rate;

  /// Saved of target, shown above the target bar while it is visible.
  final String? targetAmounts;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final theme = Theme.of(context);
    return _heroFrame(
      color: container,
      header: _heroHeader(
        icon: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(BocRadius.sm),
          ),
          child: Icon(icon, color: accent, size: 22),
        ),
        status: Container(
          padding: _heroStatusPadding,
          decoration: BoxDecoration(
            color: colors.surface,
            border: Border.all(color: accent),
            borderRadius: BorderRadius.circular(BocRadius.pill),
          ),
          child: Text(
            status,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.textPrimary,
            ),
          ),
        ),
      ),
      label: Text('Plan balance', style: theme.textTheme.bodySmall),
      amount: BocMoneyText(amount, semanticsLabel: 'Plan balance'),
      details: [
        if (rate != null) ...[
          const SizedBox(height: BocSpace.xxs),
          Text.rich(
            figureRunSpan(rate!),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ],
        DayBoundaryBuilder(
          builder: (context, now) {
            final progress = savingsProgressPresentation(
              plan,
              now: now,
              hidden: hidden,
            );
            if (progress.isEmpty) return const SizedBox.shrink();
            final amounts = targetAmounts;
            return Padding(
              padding: const EdgeInsets.only(top: BocSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (amounts != null && progress.targetFraction != null) ...[
                    MoneyAwareText(amounts, style: theme.textTheme.bodySmall),
                    const SizedBox(height: BocSpace.xs),
                  ],
                  SavingsProgressIndicator(
                    presentation: progress,
                    accent: accent,
                  ),
                ],
              ),
            );
          },
        ),
      ],
      action: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: onDeposit,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, _heroActionHeight),
            backgroundColor: colors.surface,
            foregroundColor: accent,
            side: BorderSide(color: accent),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(BocRadius.sm),
            ),
          ),
          icon: const Icon(IconsaxPlusLinear.add_circle, size: 20),
          label: const Text('Deposit'),
        ),
      ),
    );
  }
}

const _heroStatusPadding = EdgeInsets.symmetric(
  horizontal: BocSpace.sm,
  vertical: BocSpace.xxs,
);

const _heroActionHeight = BocSpace.minTouch;

/// The hero's card, rows and gaps, shared with [SavingsPlanHeroSkeleton].
Widget _heroFrame({
  required Color color,
  required Widget header,
  required Widget label,
  required Widget amount,
  required Widget action,
  List<Widget> details = const [],
}) => Container(
  width: double.infinity,
  padding: const EdgeInsets.all(BocSpace.lg),
  decoration: BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(BocRadius.lg),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      header,
      const SizedBox(height: BocSpace.md),
      label,
      const SizedBox(height: BocSpace.xxs),
      amount,
      ...details,
      const SizedBox(height: BocSpace.lg),
      action,
    ],
  ),
);

/// The hero's top row: the product icon box and the status pill.
Widget _heroHeader({required Widget icon, required Widget status}) => Row(
  children: [
    SizedBox.square(dimension: 40, child: icon),
    const Spacer(),
    status,
  ],
);

/// The plan hero's shape while the plan loads: icon, status, balance and the
/// Deposit button, in the hero's frame at the current text scale.
class SavingsPlanHeroSkeleton extends StatelessWidget {
  const SavingsPlanHeroSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final text = Theme.of(context).textTheme;
    return _heroFrame(
      color: colors.surface,
      header: _heroHeader(
        icon: const AppShimmerBlock(
          width: 40,
          height: 40,
          radius: BocRadius.sm,
        ),
        status: Container(
          padding: _heroStatusPadding,
          decoration: BoxDecoration(
            border: Border.all(color: colors.border),
            borderRadius: BorderRadius.circular(BocRadius.pill),
          ),
          child: AppShimmerLine(style: text.labelMedium, width: 56),
        ),
      ),
      label: AppShimmerLine(style: text.bodySmall, width: 84),
      // BocMoneyText's default role.
      amount: AppShimmerLine(style: text.displayMedium, width: 180),
      action: const AppShimmerBlock(
        height: _heroActionHeight,
        radius: BocRadius.sm,
      ),
    );
  }
}

/// A titled card of label/value rows. Values stack under their labels at
/// large text sizes, the same threshold `BocSummaryGrid` uses.
class SavingsFactGroup extends StatelessWidget {
  const SavingsFactGroup({required this.title, required this.rows, super.key});

  final String title;
  final List<({String label, String value})> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final stacked = _factsStacked(context);
    return _factGroupFrame(
      context,
      title: Semantics(
        header: true,
        child: Text(title, style: theme.textTheme.titleMedium),
      ),
      rows: [
        for (final item in rows)
          MergeSemantics(
            child: _factRow(
              stacked: stacked,
              label: Text(item.label, style: theme.textTheme.bodySmall),
              value: Text.rich(
                _factValueSpan(item.value),
                style: theme.textTheme.titleSmall,
                textAlign: stacked ? TextAlign.start : TextAlign.end,
              ),
            ),
          ),
      ],
    );
  }
}

final _dayCountValue = RegExp(r'^\d[\d,]* days?$|^\d[\d.,]*% ');

/// A fact's value, with amounts, percentages and day counts in the figure font. Dates stay
/// in the body font.
TextSpan _factValueSpan(String value) => TextSpan(
  children: [
    for (final part in moneySpan(value).children!)
      if (part case TextSpan(
        :final text?,
        style: null,
      ) when _dayCountValue.hasMatch(text))
        figureRunSpan(text)
      else
        part,
  ],
);

/// Values stack under their labels at large text sizes, the same threshold
/// `BocSummaryGrid` uses.
bool _factsStacked(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.3;

/// A fact group's title and card, shared with [SavingsFactGroupSkeleton].
Widget _factGroupFrame(
  BuildContext context, {
  required Widget title,
  required List<Widget> rows,
}) {
  final colors = context.bocColors;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      title,
      const SizedBox(height: BocSpace.xs),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: BocSpace.md),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(BocRadius.md),
        ),
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) Divider(height: 1, color: colors.border),
              rows[i],
            ],
          ],
        ),
      ),
    ],
  );
}

/// One label/value fact row, side by side or stacked.
Widget _factRow({
  required bool stacked,
  required Widget label,
  required Widget value,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: BocSpace.sm),
  child: stacked
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label,
            const SizedBox(height: BocSpace.xxs),
            value,
          ],
        )
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: label),
            const SizedBox(width: BocSpace.md),
            Flexible(child: value),
          ],
        ),
);

/// A fact group's shape while its facts load: a title and [rows] rows.
class SavingsFactGroupSkeleton extends StatelessWidget {
  const SavingsFactGroupSkeleton({this.rows = 3, super.key});

  final int rows;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final stacked = _factsStacked(context);
    return _factGroupFrame(
      context,
      title: AppShimmerLine(style: text.titleMedium, width: 96),
      rows: [
        for (var i = 0; i < rows; i++)
          _factRow(
            stacked: stacked,
            label: AppShimmerLine(style: text.bodySmall, width: 72),
            value: AppShimmerLine(
              style: text.titleSmall,
              width: 96,
              alignment: stacked
                  ? AlignmentDirectional.centerStart
                  : AlignmentDirectional.centerEnd,
            ),
          ),
      ],
    );
  }
}

/// One plan event: an icon, what happened, when, and the amount if it moved
/// money.
class SavingsActivityRow extends StatelessWidget {
  const SavingsActivityRow({
    required this.icon,
    required this.label,
    required this.accent,
    required this.container,
    this.date,
    this.amount,
    this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final Color container;
  final String? date;
  final String? amount;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final theme = Theme.of(context);
    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: _activityRowFrame(
          icon: DecoratedBox(
            decoration: BoxDecoration(
              color: container,
              borderRadius: BorderRadius.circular(BocRadius.sm),
            ),
            child: Icon(icon, size: 20, color: accent),
          ),
          text: [
            Text(label, style: theme.textTheme.bodyMedium),
            if (date != null) Text(date!, style: theme.textTheme.bodySmall),
          ],
          trailing: [
            if (amount != null) ...[
              const SizedBox(width: BocSpace.sm),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.36,
                ),
                child: Text(
                  amount!,
                  textAlign: TextAlign.end,
                  style: theme.textTheme.titleSmall?.figures.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
            if (onTap != null) ...[
              const SizedBox(width: BocSpace.xs),
              Icon(
                IconsaxPlusLinear.arrow_right_3,
                size: _activityChevronSize,
                color: colors.textTertiary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

const _activityChevronSize = 14.0;

/// An activity row's insets, icon box and text column, shared with
/// [SavingsActivityRowSkeleton].
Widget _activityRowFrame({
  required Widget icon,
  required List<Widget> text,
  required List<Widget> trailing,
}) => ConstrainedBox(
  constraints: const BoxConstraints(minHeight: BocSpace.minTouch),
  child: Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: BocSpace.md,
      vertical: BocSpace.sm,
    ),
    child: Row(
      children: [
        SizedBox.square(dimension: 40, child: icon),
        const SizedBox(width: BocSpace.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: text,
          ),
        ),
        ...trailing,
      ],
    ),
  ),
);

/// Plan activity rows on one card, divided between rows.
class SavingsActivityCard extends StatelessWidget {
  const SavingsActivityCard({required this.rows, super.key});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => SurfaceCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (final (index, row) in rows.indexed) ...[
          if (index > 0)
            Divider(
              height: 1,
              indent: BocSpace.md,
              endIndent: BocSpace.md,
              color: context.bocColors.border,
            ),
          row,
        ],
      ],
    ),
  );
}

/// An activity row's shape while the plan loads: icon, label, date, amount
/// and the chevron's space.
class SavingsActivityRowSkeleton extends StatelessWidget {
  const SavingsActivityRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _activityRowFrame(
      icon: const AppShimmerBlock(width: 40, height: 40, radius: BocRadius.sm),
      text: [
        AppShimmerLine(style: text.bodyMedium, width: 110),
        AppShimmerLine(style: text.bodySmall, width: 132),
      ],
      trailing: [
        const SizedBox(width: BocSpace.sm),
        AppShimmerLine(style: text.titleSmall, width: 64),
        const SizedBox(width: BocSpace.xs),
        const SizedBox(width: _activityChevronSize),
      ],
    );
  }
}

/// A short notice on the info tint, for facts the customer should read before
/// acting.
class SavingsCallout extends StatelessWidget {
  const SavingsCallout({
    required this.icon,
    required this.title,
    required this.body,
    super.key,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(BocSpace.md),
      decoration: BoxDecoration(
        color: colors.infoContainer,
        borderRadius: BorderRadius.circular(BocRadius.md),
      ),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: colors.info),
            const SizedBox(width: BocSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall),
                  const SizedBox(height: BocSpace.xxs),
                  Text(body, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
