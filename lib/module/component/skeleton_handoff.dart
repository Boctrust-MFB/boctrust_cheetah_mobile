part of '../app_flow/app_ui.dart';

/// Hands one loading slot from its [skeleton] to its [child].
///
/// The parent owns the state: it passes [loading] only while the slot has no
/// data (a refresh with data keeps [child]), picks success, empty or error for
/// [child], and sets [animateContent] only for real resolved content. Only
/// that content fades in, over the skeleton, in the same slot; empty and error
/// panels appear at once. [child] is mounted only once [loading] is false.
///
/// [identity] names what the slot shows: the session, account or query, and
/// the privacy state. A new identity drops the outgoing layer at once, so
/// nothing crossfades between accounts, sessions or masked and unmasked
/// amounts.
///
/// The parent gives the skeleton and its content the same slot constraints.
/// During the fade the content sets the slot's size and the skeleton is
/// clipped to it, so a list keeps its natural final extent.
class BocSkeletonHandoff extends StatefulWidget {
  const BocSkeletonHandoff({
    required this.identity,
    required this.loading,
    required this.skeleton,
    required this.child,
    required this.loadingLabel,
    required this.animateContent,
    super.key,
  });

  final Object identity;
  final bool loading;
  final Widget skeleton;
  final Widget child;

  /// The slot's only loading announcement; the skeleton itself is silent.
  final String loadingLabel;
  final bool animateContent;

  @override
  State<BocSkeletonHandoff> createState() => _BocSkeletonHandoffState();
}

class _BocSkeletonHandoffState extends State<BocSkeletonHandoff>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _contentOpacity;
  late final Animation<double> _skeletonOpacity;

  /// Keeps the skeleton (and its shimmer phase) as it moves under the content.
  final _skeletonKey = GlobalKey();
  bool _fading = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: BocMotion.fast,
      value: 1,
    )..addStatusListener(_onStatus);
    _contentOpacity = CurvedAnimation(
      parent: _controller,
      curve: BocMotion.curve,
    );
    _skeletonOpacity = ReverseAnimation(_contentOpacity);
  }

  /// False under reduced motion and in muted subtrees (hidden tabs, the
  /// carousel's sizing copies), where a fade would never finish.
  bool get _canAnimate =>
      !MediaQuery.disableAnimationsOf(context) &&
      TickerMode.valuesOf(context).enabled;

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _fading) {
      // Unmounts the skeleton, so its shimmer stops.
      setState(() => _fading = false);
    }
  }

  /// Drops the outgoing skeleton and shows the current state at full opacity.
  void _settle() {
    if (!_fading && _controller.value == 1) return;
    _fading = false;
    _controller.value = 1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final canAnimate = _canAnimate;
    if (_fading && !canAnimate) _settle();
  }

  @override
  void didUpdateWidget(BocSkeletonHandoff oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.identity != widget.identity ||
        widget.loading ||
        !widget.animateContent) {
      _settle();
    } else if (oldWidget.loading && _canAnimate) {
      _fading = true;
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _contentOpacity.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loading = widget.loading;
    final skeleton = KeyedSubtree(
      key: _skeletonKey,
      child: Semantics(
        container: loading,
        label: loading ? widget.loadingLabel : null,
        liveRegion: loading ? true : null,
        child: ExcludeSemantics(
          child: ExcludeFocus(child: IgnorePointer(child: widget.skeleton)),
        ),
      ),
    );
    return Stack(
      fit: StackFit.passthrough,
      children: [
        if (loading)
          skeleton
        else if (_fading)
          Positioned.fill(
            child: ClipRect(
              child: OverflowBox(
                alignment: AlignmentDirectional.topStart,
                minHeight: 0,
                maxHeight: double.infinity,
                child: FadeTransition(
                  opacity: _skeletonOpacity,
                  child: skeleton,
                ),
              ),
            ),
          ),
        if (!loading)
          FadeTransition(
            key: const ValueKey('content'),
            opacity: _contentOpacity,
            child: widget.child,
          ),
      ],
    );
  }
}
