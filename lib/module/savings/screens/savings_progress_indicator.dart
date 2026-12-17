import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../app_flow/app_ui.dart';
import '../model/savings_plan_progress.dart';

/// The height of a savings progress track, shared with its skeletons.
const kSavingsProgressTrackHeight = 6.0;

/// A plan's target bar and maturity line, as [presentation] describes them.
/// Renders only; every figure comes from `savingsProgressPresentation`.
class SavingsProgressIndicator extends StatelessWidget {
  const SavingsProgressIndicator({
    required this.presentation,
    required this.accent,
    super.key,
  });

  final SavingsProgressPresentation presentation;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final progress = presentation;
    if (progress.isEmpty) return const SizedBox.shrink();
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: context.bocColors.textSecondary);
    // Same threshold as SavingsFactGroup: parts stack at large text sizes.
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final days = progress.daysToMaturity;
    Widget label(String text, {int? days}) => stacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final part in text.split(kSavingsProgressSeparator))
                Text.rich(
                  _figureSpan(part, days: days, style: style),
                  style: style,
                ),
            ],
          )
        : Text.rich(
            _figureSpan(text, days: days, style: style),
            style: style,
          );

    const gap = SizedBox(height: BocSpace.xxs);
    final children = <Widget>[
      if (progress.targetLabel case final target?) ...[
        if (progress.targetFraction case final fraction?) ...[
          _SavingsTrack(fraction: fraction, accent: accent),
          gap,
        ],
        label(target),
      ],
      if (progress.maturityLabel case final maturity?) ...[
        if (progress.targetLabel != null) gap,
        if (progress.elapsedFraction case final fraction?) ...[
          Text('Time to maturity', style: style),
          gap,
          _SavingsTrack(fraction: fraction, accent: accent),
          gap,
        ],
        label(maturity, days: days),
      ],
    ];
    return Semantics(
      label: progress.semanticsLabel,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

/// A rounded track filled to [fraction]. A data change glides over 150 ms;
/// first layout paints the current value, and reduced motion sets it
/// immediately, settling any glide in flight.
class _SavingsTrack extends StatelessWidget {
  const _SavingsTrack({required this.fraction, required this.accent});

  final double fraction;
  final Color accent;

  Widget _bar(double value) => SizedBox(
    width: double.infinity,
    height: kSavingsProgressTrackHeight,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: accent.withValues(alpha: .2),
        borderRadius: BorderRadius.circular(BocRadius.pill),
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: FractionallySizedBox(
          widthFactor: value.clamp(0.0, 1.0),
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(BocRadius.pill),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Swapping out the builder drops any glide in flight.
    if (MediaQuery.disableAnimationsOf(context)) return _bar(fraction);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: fraction, end: fraction),
      duration: BocMotion.fast,
      curve: BocMotion.curve,
      builder: (context, value, _) => _bar(value),
    );
  }
}

final _figureRun = RegExp(r'\d[\d,]*%?');

/// [text] with its digit runs in the tabular figure font. A leading [days]
/// count sits in a slot at least three digits wide, so `10` to `9` does not
/// move "days to maturity"; larger counts widen it.
TextSpan _figureSpan(String text, {int? days, TextStyle? style}) {
  final children = <InlineSpan>[];
  var start = 0;
  for (final match in _figureRun.allMatches(text)) {
    if (match.start > start) {
      children.add(TextSpan(text: text.substring(start, match.start)));
    }
    final run = match.group(0)!;
    children.add(
      days != null && match.start == 0 && run == '$days'
          ? figureSlotSpan(
              run,
              reserve: '0' * (run.length < 3 ? 3 : run.length),
              style: style,
            )
          : TextSpan(text: run, style: const TextStyle().figures),
    );
    start = match.end;
  }
  if (start < text.length) children.add(TextSpan(text: text.substring(start)));
  return TextSpan(children: children);
}

/// Rebuilds [builder] with the current time at the next local midnight and
/// on app resume, so a day count stays current while visible. One timer, no
/// ticker or polling; it stops while its route or section is hidden and is
/// cancelled on dispose.
class DayBoundaryBuilder extends StatefulWidget {
  const DayBoundaryBuilder({required this.builder, super.key});

  final Widget Function(BuildContext context, DateTime now) builder;

  @override
  State<DayBoundaryBuilder> createState() => _DayBoundaryBuilderState();
}

class _DayBoundaryBuilderState extends State<DayBoundaryBuilder>
    with WidgetsBindingObserver {
  Timer? _timer;
  DateTime _now = DateTime.now();
  bool? _visible;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Hidden routes and inactive sections disable tickers below them.
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    if (visible) {
      _now = DateTime.now();
      _schedule();
    } else {
      _stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted && _visible == true) {
      setState(() => _now = DateTime.now());
      _schedule();
    }
  }

  void _schedule() {
    _stop();
    final midnight = DateTime(_now.year, _now.month, _now.day + 1);
    _timer = Timer(midnight.difference(_now), () {
      _timer = null;
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      _schedule();
    });
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _now);
}
