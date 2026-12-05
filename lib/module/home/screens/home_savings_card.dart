import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/app_router.dart';
import '../../../app/boc_icons.dart';
import '../../../app/feature_capability.dart';
import '../../../app/route_arguments.dart';
import '../../../app/theme.dart';
import '../../../utils/utils.dart';
import '../../app_flow/app_ui.dart';
import '../../core_banking/model/core_money.dart';
import '../../savings/model/savings_plan_models.dart';
import '../../savings/provider/flex_interest_provider.dart';
import '../../savings/provider/savings_plan_provider.dart';
import '../provider/home_provider.dart';

const _hiddenAmount = '₦ ••••••';

/// One running plan with its amounts already read as kobo.
class _RunningPlan {
  _RunningPlan(this.plan)
    : principalKobo = _kobo(plan.principal),
      targetKobo = _kobo(plan.target);

  final SavingsPlan plan;
  final BigInt? principalKobo;
  final BigInt? targetKobo;

  static BigInt? _kobo(String? amount) {
    final kobo = balanceToKobo(amount);
    return kobo == null ? null : BigInt.parse(kobo);
  }

  /// Principal over target as a fraction of 100%, when both are readable and
  /// the target is above zero.
  int? get percent {
    final principal = principalKobo;
    final target = targetKobo;
    if (principal == null || target == null || target <= BigInt.zero) {
      return null;
    }
    final value = principal * BigInt.from(100) ~/ target;
    return value > BigInt.from(100) ? 100 : value.toInt();
  }
}

/// Home's "Your savings" card: what the customer has put away in SmartSave
/// and Fixed Deposit plans, with Flex interest and the two largest plans.
/// Optional: it never shows an error, it disappears.
class HomeSavingsCard extends ConsumerWidget {
  const HomeSavingsCard({required this.onNavigate, super.key});

  final void Function(String route, {AppRouteArguments? arguments}) onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    bool available(FeatureCapability capability) =>
        ref.watch(featureAvailabilityProvider(capability)).isAvailable;
    if (!available(FeatureCapability.savingsPlansView)) {
      return const SizedBox.shrink();
    }

    final reads = [
      ref.watch(savingsPlansProvider(SavingsProductType.smartSave)),
      ref.watch(savingsPlansProvider(SavingsProductType.fixed)),
    ];
    final groups = [for (final read in reads) ?read.value?.data];
    final failed = reads.length - groups.length;
    // A read with neither data nor a result yet is still loading.
    final loading = reads.any((read) => read.value == null && !read.hasError);
    final body = loading
        ? const _SavingsSkeleton()
        : failed == reads.length
        ? null
        : _content(context, ref, groups, failed, available);
    if (body == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: BocSpace.md),
      child: body,
    );
  }

  Widget? _content(
    BuildContext context,
    WidgetRef ref,
    List<List<SavingsProductGroup>> groups,
    int failed,
    bool Function(FeatureCapability) available,
  ) {
    final running = [
      for (final group in groups.expand((list) => list))
        for (final plan in group.plans)
          if (plan.status == SavingsPlanStatus.active ||
              plan.status == SavingsPlanStatus.pendingFunding)
            _RunningPlan(plan),
    ];

    if (running.isEmpty) {
      if (failed > 0) return null;
      if (!available(FeatureCapability.smartSaveCreate) &&
          !available(FeatureCapability.fixedDepositCreate)) {
        return null;
      }
      return _InviteCard(onTap: () => onNavigate(AppRoutes.savingsHub));
    }

    final hidden = ref.watch(homeBalanceHiddenProvider);
    BigInt? total = failed > 0 ? null : BigInt.zero;
    for (final item in running) {
      final principal = item.principalKobo;
      total = principal == null || total == null ? null : total + principal;
    }
    final count = '${running.length} ${running.length == 1 ? 'plan' : 'plans'}';
    final totalText = total == null
        ? null
        : hidden
        ? _hiddenAmount
        : formatApiAmount(koboToNaira(total.toString()), currency: 'NGN');
    final headline = totalText == null ? count : '$totalText saved in $count';

    String? interestLine;
    if (available(FeatureCapability.flexInterestView)) {
      final interest = ref
          .watch(flexInterestProvider)
          .value
          ?.data
          ?.currentMonthAccruedInterest;
      final amount = hidden
          ? (interest == null ? null : _hiddenAmount)
          : formatApiAmount(interest, currency: 'NGN');
      if (amount != null) interestLine = 'Flex interest this month +$amount';
    }

    final top = [...running]
      ..sort((a, b) {
        final left = a.principalKobo;
        final right = b.principalKobo;
        if (left == null && right == null) return 0;
        if (left == null) return 1;
        if (right == null) return -1;
        return right.compareTo(left);
      });

    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text('Your savings', style: theme.textTheme.titleMedium),
              ),
            ),
            TextButton(
              onPressed: () => onNavigate(AppRoutes.savingsHub),
              child: const Text('See all'),
            ),
          ],
        ),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(headline, style: theme.textTheme.titleMedium?.figures),
              if (interestLine != null) ...[
                const SizedBox(height: BocSpace.xxs),
                Text(
                  interestLine,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.bocColors.textSecondary,
                  ),
                ),
              ],
              for (final item in top.take(2)) ...[
                const SizedBox(height: BocSpace.xs),
                _PlanRow(
                  item: item,
                  onTap: () => onNavigate(
                    AppRoutes.savingsPlanDetail,
                    arguments: AppRouteArguments(entityId: item.plan.id),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({required this.item, required this.onTap});

  final _RunningPlan item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.bocColors;
    final plan = item.plan;
    final accent = switch (plan.type) {
      SavingsProductType.flex => colors.flexAccent,
      SavingsProductType.smartSave => colors.smartSaveAccent,
      SavingsProductType.fixed => colors.fixedAccent,
      SavingsProductType.padi => colors.padiAccent,
    };
    final percent = item.percent;
    final maturity = plan.maturityDate;
    final detail = percent != null
        ? '$percent% of target'
        : maturity != null
        ? 'Matures ${DateFormat('d MMM').format(maturity)}'
        : null;

    return Semantics(
      button: true,
      excludeSemantics: true,
      label: detail == null ? plan.name : '${plan.name}, $detail',
      onTap: onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(BocRadius.sm),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: BocSpace.xxl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: BocSpace.xs,
                    height: BocSpace.xs,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: BocSpace.xs),
                  Expanded(
                    child: Text(
                      plan.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: BocSpace.xxs),
              if (percent != null)
                Row(
                  children: [
                    Expanded(
                      child: LinearProgressIndicator(
                        value: percent / 100,
                        minHeight: BocSpace.xs,
                        backgroundColor: colors.surfaceMuted,
                        valueColor: AlwaysStoppedAnimation(accent),
                        borderRadius: BorderRadius.circular(BocRadius.pill),
                      ),
                    ),
                    const SizedBox(width: BocSpace.xs),
                    Text('$percent%', style: theme.textTheme.labelMedium),
                  ],
                )
              else if (maturity != null)
                Text(
                  'Matures ${DateFormat('d MMM').format(maturity)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InviteCard extends StatelessWidget {
  const _InviteCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: 'Start saving towards a goal',
      onTap: onTap,
      child: Material(
        color: colors.smartSaveContainer,
        borderRadius: BorderRadius.circular(BocRadius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(BocRadius.md),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: BocSpace.xxl),
            child: Padding(
              padding: const EdgeInsets.all(BocSpace.md),
              child: Row(
                children: [
                  Icon(BocIcons.savings, color: colors.smartSaveAccent),
                  const SizedBox(width: BocSpace.sm),
                  Expanded(
                    child: Text(
                      'Start saving towards a goal',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SavingsSkeleton extends StatelessWidget {
  const _SavingsSkeleton();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading your savings',
    liveRegion: true,
    child: const ExcludeSemantics(
      child: SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppShimmerBlock(width: 180, height: 18),
            SizedBox(height: BocSpace.xs),
            AppShimmerBlock(width: 140, height: 12),
            SizedBox(height: BocSpace.md),
            AppShimmerBlock(width: 110, height: 14),
            SizedBox(height: BocSpace.xs),
            AppShimmerBlock(height: BocSpace.xs),
            SizedBox(height: BocSpace.md),
            AppShimmerBlock(width: 110, height: 14),
            SizedBox(height: BocSpace.xs),
            AppShimmerBlock(height: BocSpace.xs),
          ],
        ),
      ),
    ),
  );
}
