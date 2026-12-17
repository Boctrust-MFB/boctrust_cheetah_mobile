part of '../app_flow/app_ui.dart';

/// Crossfades and blurs a control's glyph when [state] changes. The parent
/// control owns semantics; [child] is its existing artwork. Rebuilds with the
/// same [state] update the child without replaying the transition.
class BocAnimatedIcon extends StatefulWidget {
  const BocAnimatedIcon({
    required this.state,
    required this.child,
    this.size = 24,
    super.key,
  });

  final Object state;
  final Widget child;
  final double size;

  @override
  State<BocAnimatedIcon> createState() => _BocAnimatedIconState();
}

class _BocAnimatedIconState extends State<BocAnimatedIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Widget? _outgoing;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: BocMotion.fast)
      ..addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _outgoing != null) {
      setState(() => _outgoing = null);
    }
  }

  @override
  void didUpdateWidget(BocAnimatedIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state == widget.state) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _outgoing = null;
      return;
    }
    // A new state mid-flight drops the obsolete outgoing layer.
    _outgoing = oldWidget.child;
    _controller.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_outgoing != null && MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _outgoing = null;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _layer(Widget child, double opacity, double sigma) {
    var layer = child;
    if (sigma > 0.01) {
      layer = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: layer,
      );
    }
    return Opacity(
      opacity: opacity,
      child: Center(child: layer),
    );
  }

  @override
  Widget build(BuildContext context) {
    final outgoing = _outgoing;
    return SizedBox.square(
      dimension: widget.size,
      child: outgoing == null
          ? Center(child: widget.child)
          : AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final t = BocMotion.curve.transform(_controller.value);
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    ExcludeSemantics(
                      child: IgnorePointer(
                        child: _layer(
                          outgoing,
                          1 - t,
                          t * BocMotion.iconBlurSigma,
                        ),
                      ),
                    ),
                    _layer(widget.child, t, (1 - t) * BocMotion.iconBlurSigma),
                  ],
                );
              },
            ),
    );
  }
}
