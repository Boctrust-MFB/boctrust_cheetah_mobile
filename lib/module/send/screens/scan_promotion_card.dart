import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../../../app/theme.dart';

const _cycle = Duration(milliseconds: 3000);
const _movingFraction = 900 / 3000;
const _bounce = 5.0;

class ScanPromotionCard extends StatefulWidget {
  const ScanPromotionCard({
    required this.featured,
    required this.available,
    required this.onTap,
    super.key,
  });

  final bool featured;
  final bool available;
  final VoidCallback onTap;

  @override
  State<ScanPromotionCard> createState() => _ScanPromotionCardState();
}

class _ScanPromotionCardState extends State<ScanPromotionCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _cycle,
  );

  bool get _featured => widget.featured && widget.available;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ScanPromotionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final animate = _featured && !MediaQuery.disableAnimationsOf(context);
    if (animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!animate && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final theme = Theme.of(context);
    final featured = _featured;
    final subtitle = widget.available
        ? 'Point your camera at account details to fill the recipient faster.'
        : 'Not available yet';
    return Semantics(
      button: true,
      label: 'Scan to pay. $subtitle',
      excludeSemantics: true,
      onTap: widget.onTap,
      child: Material(
        color: featured ? Colors.transparent : colors.surface,
        child: Ink(
          decoration: featured
              ? BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [colors.bluePale, colors.goldPale],
                  ),
                )
              : null,
          child: InkWell(
            onTap: widget.onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 104),
              child: Padding(
                padding: const EdgeInsets.all(BocSpace.md),
                child: Row(
                  children: [
                    SizedBox(
                      width: 52,
                      height: 52,
                      child: featured
                          ? RepaintBoundary(
                              child: AnimatedBuilder(
                                animation: _controller,
                                builder: (context, _) => CustomPaint(
                                  painter: _ScannerArtPainter(
                                    progress: _controller.value,
                                    frame: colors.blueStrong,
                                    card: colors.surface,
                                    accent: colors.flexAccent,
                                    line: colors.successText,
                                  ),
                                ),
                              ),
                            )
                          : DecoratedBox(
                              decoration: BoxDecoration(
                                color: colors.bluePale,
                                borderRadius: BorderRadius.circular(
                                  BocRadius.md,
                                ),
                              ),
                              child: Icon(
                                IconsaxPlusLinear.scan_barcode,
                                size: 28,
                                color: widget.available
                                    ? colors.blueStrong
                                    : colors.textDisabled,
                              ),
                            ),
                    ),
                    const SizedBox(width: BocSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Scan to pay',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: BocSpace.xxs),
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: BocSpace.xs),
                    Icon(
                      IconsaxPlusLinear.arrow_right_3,
                      color: colors.textTertiary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScannerArtPainter extends CustomPainter {
  const _ScannerArtPainter({
    required this.progress,
    required this.frame,
    required this.card,
    required this.accent,
    required this.line,
  });

  final double progress;
  final Color frame;
  final Color card;
  final Color accent;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final moving = (progress / _movingFraction).clamp(0.0, 1.0);
    final lift = -_bounce * math.sin(math.pi * moving);
    canvas.translate(0, lift);

    final w = size.width;
    final h = size.height;
    const inset = 3.0;
    const arm = 12.0;
    final corners = Paint()
      ..color = frame
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(inset, inset + arm)
      ..lineTo(inset, inset)
      ..lineTo(inset + arm, inset)
      ..moveTo(w - inset - arm, inset)
      ..lineTo(w - inset, inset)
      ..lineTo(w - inset, inset + arm)
      ..moveTo(w - inset, h - inset - arm)
      ..lineTo(w - inset, h - inset)
      ..lineTo(w - inset - arm, h - inset)
      ..moveTo(inset + arm, h - inset)
      ..lineTo(inset, h - inset)
      ..lineTo(inset, h - inset - arm);
    canvas.drawPath(path, corners);

    final cardRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(13, 17, w - 26, h - 34),
      const Radius.circular(4),
    );
    canvas.drawRRect(cardRect, Paint()..color = card);
    canvas.drawRRect(
      cardRect,
      Paint()
        ..color = frame.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final bar = Paint()
      ..color = accent
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3;
    canvas.drawLine(Offset(18, 24), Offset(w - 20, 24), bar);
    bar.color = frame.withValues(alpha: 0.5);
    canvas.drawLine(Offset(18, 31), Offset(w - 28, 31), bar);

    if (moving > 0 && moving < 1) {
      final y = inset + (h - 2 * inset) * moving;
      canvas.drawLine(
        Offset(inset + 2, y),
        Offset(w - inset - 2, y),
        Paint()
          ..color = line.withValues(alpha: math.sin(math.pi * moving))
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_ScannerArtPainter old) =>
      old.progress != progress ||
      old.frame != frame ||
      old.card != card ||
      old.accent != accent ||
      old.line != line;
}
