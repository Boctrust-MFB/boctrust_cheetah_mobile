import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/material.dart' show DateUtils;
import 'package:intl/intl.dart' show DateFormat;

import '../../core_banking/model/core_money.dart';
import 'savings_plan_models.dart';

/// Joins the parts of a progress caption. The indicator puts each part on
/// its own line at large text sizes.
const kSavingsProgressSeparator = ' · ';

/// What a plan's progress indicator shows: how far the principal is toward
/// the target, and how far the plan is toward its maturity date. Both are
/// display facts read from Core; neither implies a payout or unlocks an
/// action. Fields are null when there is nothing honest to show.
@immutable
class SavingsProgressPresentation {
  const SavingsProgressPresentation({
    this.targetFraction,
    this.targetPercent,
    this.targetReached = false,
    this.elapsedFraction,
    this.daysToMaturity,
    this.targetLabel,
    this.maturityLabel,
    this.semanticsLabel,
  });

  /// Principal over target, 0 to 1. Null when hidden or unreadable.
  final double? targetFraction;

  /// [targetFraction] as a whole percent, rounded down so a nearly funded
  /// plan never reads as 100.
  final int? targetPercent;

  /// The principal has reached the target. Says nothing about maturity.
  final bool targetReached;

  /// Calendar days of the term elapsed, 0 to 1. Only for a started plan with
  /// a valid start and maturity and no target bar.
  final double? elapsedFraction;

  /// Local calendar days until the maturity date, while counting down.
  final int? daysToMaturity;

  /// `42% of target`, `Target reached` or `Savings progress hidden`.
  final String? targetLabel;

  /// The countdown or date line, parts joined by [kSavingsProgressSeparator].
  final String? maturityLabel;

  /// One summary naming each dimension, for the indicator's semantics.
  final String? semanticsLabel;

  bool get isEmpty => targetLabel == null && maturityLabel == null;
}

/// The one place a plan's target progress and maturity countdown are
/// computed. [now] is injected so the day count is the same on every
/// surface; [hidden] removes every financial figure, ratio and bar.
SavingsProgressPresentation savingsProgressPresentation(
  SavingsPlan plan, {
  required DateTime now,
  required bool hidden,
}) {
  final status = plan.status;
  // Withdrawn, cancelled and unknown plans show their status, not progress.
  if (status != SavingsPlanStatus.active &&
      status != SavingsPlanStatus.pendingFunding &&
      status != SavingsPlanStatus.matured) {
    return const SavingsProgressPresentation();
  }

  // Only SmartSave plans have a savings target, and only while it is being
  // saved towards; a Fixed Deposit always shows time, never money saved.
  final points =
      plan.type == SavingsProductType.smartSave &&
          status != SavingsPlanStatus.matured
      ? _targetBasisPoints(plan.principal, plan.target)
      : null;
  final hasTarget = points != null;
  final reached = points == _fullBasisPoints;
  final percent = points == null ? null : points ~/ 100;
  final targetLabel = !hasTarget
      ? null
      : hidden
      ? 'Savings progress hidden'
      : reached
      ? 'Target reached'
      : '$percent% of target';

  final today = DateUtils.dateOnly(now);
  final maturity = _localDate(plan.maturityDate);
  final start = _localDate(plan.startDate);
  final date = maturity == null ? null : _format(maturity);
  // A time bar only stands in for a missing target bar, and only over a
  // real interval; no start is invented from createdAt or tenorDays.
  final interval = !hasTarget && start != null && maturity != null
      ? _daysBetween(start, maturity)
      : 0;

  String? maturityLabel;
  int? days;
  double? elapsed;
  switch (status) {
    case SavingsPlanStatus.pendingFunding:
      // The term has not started: the published date only.
      if (date != null) maturityLabel = 'Matures $date';
    case SavingsPlanStatus.matured:
      maturityLabel = date == null
          ? 'Matured'
          : 'Matured$kSavingsProgressSeparator$date';
      if (interval > 0) elapsed = 1;
    case SavingsPlanStatus.active when maturity != null:
      final left = _daysBetween(today, maturity);
      final startsLater = start != null && start.isAfter(today);
      if (left < 0) {
        // Core still says active; the date alone completes nothing, so no
        // client-derived full bar either.
        maturityLabel =
            'Maturity date reached${kSavingsProgressSeparator}Status awaiting '
            'update';
      } else if (startsLater) {
        maturityLabel =
            'Starts ${_format(start)}${kSavingsProgressSeparator}Matures $date';
      } else if (left == 0) {
        days = 0;
        maturityLabel = 'Maturity date is today';
      } else {
        days = left;
        maturityLabel =
            '$left ${left == 1 ? 'day' : 'days'} to maturity'
            '${kSavingsProgressSeparator}Matures $date';
      }
      if (interval > 0 && !startsLater && left >= 0) {
        elapsed = (_daysBetween(start!, today) / interval).clamp(0.0, 1.0);
      }
    default:
      break;
  }

  final summary = [
    if (hasTarget)
      hidden
          ? 'Savings progress hidden'
          : reached
          ? 'Savings target reached'
          : '$percent percent of savings target',
    if (maturityLabel != null)
      maturityLabel.replaceAll(kSavingsProgressSeparator, ', '),
  ];

  return SavingsProgressPresentation(
    targetFraction: hidden || points == null ? null : points / _fullBasisPoints,
    targetPercent: hidden ? null : percent,
    targetReached: !hidden && reached,
    elapsedFraction: elapsed,
    daysToMaturity: days,
    targetLabel: targetLabel,
    maturityLabel: maturityLabel,
    semanticsLabel: summary.isEmpty ? null : summary.join('. '),
  );
}

const _fullBasisPoints = 10000;

/// Principal over target in basis points, clamped to 0…10000, with no
/// floating point and no projected interest. Null unless the principal is a
/// non-negative decimal and the target one above zero.
int? _targetBasisPoints(String? principal, String? target) {
  final saved = balanceToKobo(principal);
  final goal = balanceToKobo(target);
  if (saved == null || goal == null) return null;
  final goalKobo = BigInt.parse(goal);
  if (goalKobo <= BigInt.zero) return null;
  final points =
      BigInt.parse(saved) * BigInt.from(_fullBasisPoints) ~/ goalKobo;
  return points > BigInt.from(_fullBasisPoints)
      ? _fullBasisPoints
      : points.toInt();
}

/// Core sends date-only strings, which parse as local midnight; a value
/// with a time and offset is moved to local time before taking its date.
DateTime? _localDate(DateTime? value) =>
    value == null ? null : DateUtils.dateOnly(value.toLocal());

/// Whole calendar days from [from] to [to], unaffected by daylight saving.
int _daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

String _format(DateTime date) => DateFormat('d MMM yyyy').format(date);
