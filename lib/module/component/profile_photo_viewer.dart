part of '../app_flow/app_ui.dart';

/// Opens [imageUrl] full screen: pinch or double-tap to zoom, drag to pan,
/// drag up or down (when not zoomed), Back or Close to dismiss.
Future<void> showProfilePhotoPreview(
  BuildContext context, {
  required String imageUrl,
}) {
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: false,
      transitionDuration: reduceMotion ? Duration.zero : BocMotion.normal,
      reverseTransitionDuration: reduceMotion
          ? Duration.zero
          : BocMotion.normal,
      pageBuilder: (context, animation, secondaryAnimation) =>
          ProfilePhotoViewer(imageUrl: imageUrl),
      transitionsBuilder: (context, animation, secondaryAnimation, child) =>
          FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: BocMotion.curve),
            child: child,
          ),
    ),
  );
}

class ProfilePhotoViewer extends StatefulWidget {
  const ProfilePhotoViewer({required this.imageUrl, super.key});

  final String imageUrl;

  @override
  State<ProfilePhotoViewer> createState() => _ProfilePhotoViewerState();
}

class _ProfilePhotoViewerState extends State<ProfilePhotoViewer>
    with SingleTickerProviderStateMixin {
  static const _maxScale = 5.0;
  static const _doubleTapScale = 2.5;

  /// Drag distance, as a share of the screen height, that closes the viewer.
  static const _dismissFraction = 0.18;

  final _transform = TransformationController();
  late final AnimationController _zoomAnimation = AnimationController(
    vsync: this,
    duration: BocMotion.normal,
  )..addListener(_applyZoomStep);
  Animation<Matrix4>? _zoomTween;
  Offset _doubleTapAt = Offset.zero;
  double _dragOffset = 0;
  bool _dismissDrag = false;

  bool get _zoomedIn => _transform.value.getMaxScaleOnAxis() > 1.01;

  @override
  void dispose() {
    _zoomAnimation.dispose();
    _transform.dispose();
    super.dispose();
  }

  void _applyZoomStep() {
    final tween = _zoomTween;
    if (tween != null) _transform.value = tween.value;
  }

  void _toggleZoom() {
    final Matrix4 target;
    if (_zoomedIn) {
      target = Matrix4.identity();
    } else {
      final point = _doubleTapAt;
      target = Matrix4.identity()
        ..translateByDouble(
          -point.dx * (_doubleTapScale - 1),
          -point.dy * (_doubleTapScale - 1),
          0,
          1,
        )
        ..scaleByDouble(_doubleTapScale, _doubleTapScale, 1, 1);
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _transform.value = target;
      return;
    }
    _zoomTween = Matrix4Tween(
      begin: _transform.value,
      end: target,
    ).animate(CurvedAnimation(parent: _zoomAnimation, curve: BocMotion.curve));
    _zoomAnimation.forward(from: 0);
  }

  void _close() => Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final fade = (1 - _dragOffset.abs() / (height * 0.5)).clamp(0.0, 1.0);

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      label: 'Profile photo',
      child: Scaffold(
        backgroundColor: Colors.black.withValues(alpha: fade),
        body: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onDoubleTapDown: (details) =>
                    _doubleTapAt = details.localPosition,
                onDoubleTap: _toggleZoom,
                child: Transform.translate(
                  offset: Offset(0, _dragOffset),
                  child: InteractiveViewer(
                    transformationController: _transform,
                    maxScale: _maxScale,
                    // One finger dragging an unzoomed photo moves it toward
                    // closing; pinching and panning a zoomed photo never do.
                    onInteractionStart: (details) =>
                        _dismissDrag = details.pointerCount == 1 && !_zoomedIn,
                    onInteractionUpdate: (details) {
                      if (!_dismissDrag) return;
                      if (details.pointerCount > 1 || _zoomedIn) {
                        setState(() {
                          _dismissDrag = false;
                          _dragOffset = 0;
                        });
                        return;
                      }
                      setState(() => _dragOffset += details.focalPointDelta.dy);
                    },
                    onInteractionEnd: (details) {
                      final dismiss =
                          _dismissDrag &&
                          (details.velocity.pixelsPerSecond.dy.abs() > 900 ||
                              _dragOffset.abs() > height * _dismissFraction);
                      _dismissDrag = false;
                      if (dismiss) {
                        _close();
                      } else {
                        setState(() => _dragOffset = 0);
                      }
                    },
                    child: Center(
                      child: CachedNetworkImage(
                        imageUrl: widget.imageUrl,
                        fit: BoxFit.contain,
                        placeholder: (context, url) =>
                            const CircularProgressIndicator(
                              color: BocColors.goldLight,
                            ),
                        errorWidget: (context, url, error) => const Padding(
                          padding: EdgeInsets.all(BocSpace.lg),
                          child: Text(
                            "Couldn't load your photo.",
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(BocSpace.xs),
                  child: IconButton(
                    onPressed: _close,
                    tooltip: 'Close',
                    iconSize: 24,
                    constraints: const BoxConstraints.tightFor(
                      width: 48,
                      height: 48,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black.withValues(alpha: 0.45),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(IconsaxPlusLinear.close_circle),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
