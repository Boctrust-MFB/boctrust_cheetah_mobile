import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_router.dart';
import '../../../app/boc_icons.dart';
import '../../../app/feature_capability.dart';
import '../../../app/route_arguments.dart';
import '../../../app/theme.dart';
import '../../../utils/utils.dart';
import '../../app_flow/app_ui.dart';
import '../../core_banking/model/core_money.dart';
import '../../onboarding/provider/auth_session_provider.dart';
import '../../savings/model/savings_plan_models.dart';
import '../../savings/model/savings_plan_progress.dart';
import '../../savings/provider/flex_interest_provider.dart';
import '../../savings/provider/savings_plan_provider.dart';
import '../../savings/screens/savings_progress_indicator.dart';
import '../provider/home_provider.dart';

const _hiddenAmount = '₦ ••••••';

/// The header row's height, shared by the skeleton and the real card.
const _headerHeight = BocSpace.minTouch;

/// One running plan with its principal already read as kobo, for the total
/// and the ordering. Its progress comes from `savingsProgressPresentation`.
class _RunningPlan {
  _RunningPlan(this.plan) : principalKobo = _kobo(plan.principal);

  final SavingsPlan plan;
  final BigInt? principalKobo;

  static BigInt? _kobo(String? amount) {
    final kobo = balanceToKobo(amount);
    return kobo == null ? null : BigInt.parse(kobo);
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
    final hidden = ref.watch(homeBalanceHiddenProvider);
    final content = loading || failed == reads.length
        ? null
        : _content(context, ref, groups, failed, available, hidden);
    if (!loading && content == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: BocSpace.md),
      child: BocSkeletonHandoff(
        identity: (ref.watch(authSessionProvider)?.userId, hidden),
        loading: loading,
        skeleton: const _SavingsSkeleton(),
        loadingLabel: 'Loading your savings',
        // Only the plan summary fades in; the invite appears at once.
        animateContent: content?.isSummary ?? false,
        child: content?.child ?? const SizedBox.shrink(),
      ),
    );
  }

  ({Widget child, bool isSummary})? _content(
    BuildContext context,
    WidgetRef ref,
    List<List<SavingsProductGroup>> groups,
    int failed,
    bool Function(FeatureCapability) available,
    bool hidden,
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
      return (
        child: _InviteCard(onTap: () => onNavigate(AppRoutes.savingsHub)),
        isSummary: false,
      );
    }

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
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _headerHeight),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Your savings',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => onNavigate(AppRoutes.savingsHub),
                child: const Text('See all'),
              ),
            ],
          ),
        ),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(headline, style: theme.textTheme.titleMedium?.figures),
              if (interestLine != null) ...[
                const SizedBox(height: BocSpace.xxs),
                MoneyAwareText(
                  interestLine,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.bocColors.textSecondary,
                  ),
                ),
              ],
              for (final item in top.take(2)) ...[
                const SizedBox(height: BocSpace.xs),
                _PlanRow(
                  key: ValueKey(item.plan.id),
                  plan: item.plan,
                  hidden: hidden,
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
    return (child: summary, isSummary: true);
  }
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({
    required this.plan,
    required this.hidden,
    required this.onTap,
    super.key,
  });

  final SavingsPlan plan;
  final bool hidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.bocColors;
    final accent = switch (plan.type) {
      SavingsProductType.flex => colors.flexAccent,
      SavingsProductType.smartSave => colors.smartSaveAccent,
      SavingsProductType.fixed => colors.fixedAccent,
      SavingsProductType.padi => colors.padiAccent,
    };

    return DayBoundaryBuilder(
      builder: (context, now) {
        final progress = savingsProgressPresentation(
          plan,
          now: now,
          hidden: hidden,
        );
        // The row has no status pill, so a plan not yet funded says so.
        final awaiting = plan.status == SavingsPlanStatus.pendingFunding;
        final summary = [
          if (awaiting) SavingsPlanStatus.pendingFunding.label,
          ?progress.semanticsLabel,
        ];
        return Semantics(
          button: true,
          excludeSemantics: true,
          label: summary.isEmpty
              ? plan.name
              : '${plan.name}, ${summary.join('. ')}',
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
                  if (awaiting) ...[
                    const SizedBox(height: BocSpace.xxs),
                    Text(
                      SavingsPlanStatus.pendingFunding.label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                  if (!progress.isEmpty) ...[
                    const SizedBox(height: BocSpace.xxs),
                    SavingsProgressIndicator(
                      presentation: progress,
                      accent: accent,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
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

/// Reserves the header row and the summary card. The handoff owns the
/// loading announcement.
class _SavingsSkeleton extends StatelessWidget {
  const _SavingsSkeleton();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        height: _headerHeight,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppShimmerBlock(width: 110, height: 16),
        ),
      ),
      SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppShimmerBlock(width: 180, height: 18),
            SizedBox(height: BocSpace.xs),
            AppShimmerBlock(width: 140, height: 12),
            SizedBox(height: BocSpace.md),
            AppShimmerBlock(width: 110, height: 14),
            SizedBox(height: BocSpace.xs),
            AppShimmerBlock(height: kSavingsProgressTrackHeight),
            SizedBox(height: BocSpace.xxs),
            AppShimmerBlock(width: 160, height: 12),
            SizedBox(height: BocSpace.md),
            AppShimmerBlock(width: 110, height: 14),
            SizedBox(height: BocSpace.xs),
            AppShimmerBlock(height: kSavingsProgressTrackHeight),
            SizedBox(height: BocSpace.xxs),
            AppShimmerBlock(width: 160, height: 12),
          ],
        ),
      ),
    ],
  );
}
