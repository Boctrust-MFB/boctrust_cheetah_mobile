part of '../app_flow/app_ui.dart';

/// Pulses a halo once behind [child]'s glyph each time [successRevision]
/// increases. First mount and ordinary rebuilds never pulse; a newer
/// revision replaces a pulse still in flight. The halo is painted inside
/// [child]'s own bounds in the ambient [IconTheme] colour, so the control
/// never moves or resizes. High contrast draws a solid outline instead of a
/// translucent halo; reduced motion skips the pulse.
class BocSuccessPulse extends StatefulWidget {
  const BocSuccessPulse({
    required this.successRevision,
    required this.child,
    super.key,
  });

  final int successRevision;
  final Widget child;

  @override
  State<BocSuccessPulse> createState() => _BocSuccessPulseState();
}

class _BocSuccessPulseState extends State<BocSuccessPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: BocMotion.pulse);
  }

  @override
  void didUpdateWidget(BocSuccessPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.successRevision <= oldWidget.successRevision) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.reset();
      return;
    }
    _controller.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating && MediaQuery.disableAnimationsOf(context)) {
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SuccessPulsePainter(
        progress: _controller,
        color: IconTheme.of(context).color ?? context.bocColors.textPrimary,
        highContrast: MediaQuery.highContrastOf(context),
      ),
      child: widget.child,
    );
  }
}

class _SuccessPulsePainter extends CustomPainter {
  _SuccessPulsePainter({
    required this.progress,
    required this.color,
    required this.highContrast,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final bool highContrast;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t <= 0 || t >= 1) return;
    // The halo grows from the glyph's box over the pulse.
    final grow = BocMotion.pulseSpread * BocMotion.curve.transform(t);
    final inset = math.min(BocMotion.pulseGlyphInset, size.shortestSide / 2);
    final rect = (Offset.zero & size).deflate(math.max(0, inset - grow));
    final halo = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.shortestSide / 2),
    );
    if (highContrast) {
      // Solid for the whole pulse window: no fade, fill or glow.
      const stroke = 2.0;
      canvas.drawRRect(
        halo.deflate(stroke / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = color,
      );
    } else {
      // Translucent halo, 0→peak→0.
      final envelope = math.sin(math.pi * t);
      canvas.drawRRect(
        halo,
        Paint()
          ..color = color.withValues(
            alpha: BocMotion.pulsePeakOpacity * envelope,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_SuccessPulsePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.highContrast != highContrast;
}

/// A copy control that confirms a successful copy: one pulse plus a check
/// glyph for [BocMotion.copyConfirmation]. Only an explicit `true` from
/// [onCopy] counts; pressing, pending, `false` and rebuilds show nothing.
/// [builder] draws the button with the given `onPressed` and swaps its
/// artwork through [BocAnimatedIcon] on `copied`. Text confirmation stays
/// with [onCopy]'s caller; this adds no announcement or haptic.
class BocCopyFeedback extends StatefulWidget {
  const BocCopyFeedback({
    required this.onCopy,
    required this.builder,
    super.key,
  });

  final Future<bool> Function()? onCopy;
  final Widget Function(
    BuildContext context,
    VoidCallback? onPressed,
    bool copied,
  )
  builder;

  @override
  State<BocCopyFeedback> createState() => _BocCopyFeedbackState();
}

class _BocCopyFeedbackState extends State<BocCopyFeedback> {
  int _successRevision = 0;
  bool _copied = false;
  Timer? _reset;

  Future<void> _copy() async {
    final onCopy = widget.onCopy;
    if (onCopy == null) return;
    final copied = await onCopy();
    if (!copied || !mounted) return;
    _reset?.cancel();
    setState(() {
      _successRevision++;
      _copied = true;
    });
    _reset = Timer(BocMotion.copyConfirmation, () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BocSuccessPulse(
      successRevision: _successRevision,
      child: widget.builder(
        context,
        widget.onCopy == null ? null : _copy,
        _copied,
      ),
    );
  }
}
