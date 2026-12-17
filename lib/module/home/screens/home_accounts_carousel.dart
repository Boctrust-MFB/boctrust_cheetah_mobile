import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../../../app/theme.dart';

class HomeAccountCarouselPage {
  const HomeAccountCarouselPage({
    required this.id,
    required this.label,
    required this.child,
    required this.retainSelectionOnRefresh,
  });
  final String id, label;
  final Widget child;
  final bool retainSelectionOnRefresh;
}

/// Reachable-stop interpolation so the last card (whose raw page is
/// fractional with padEnds false) reports a whole-number logical page.
double _logicalPageForPixels({
  required double pixels,
  required double viewportDimension,
  required double minScrollExtent,
  required double maxScrollExtent,
  required int pageCount,
  double fallback = 0,
}) {
  final pageExtent = viewportDimension * _HomeAccountsCarouselState._fraction;
  if (pageCount < 2 ||
      !pixels.isFinite ||
      !pageExtent.isFinite ||
      !minScrollExtent.isFinite ||
      !maxScrollExtent.isFinite ||
      pageExtent <= 0 ||
      maxScrollExtent <= minScrollExtent) {
    return fallback;
  }
  final clamped = pixels.clamp(minScrollExtent, maxScrollExtent).toDouble();
  if (clamped <= minScrollExtent) return 0;
  if (clamped >= maxScrollExtent) return (pageCount - 1).toDouble();
  final k = (pixels / pageExtent).floor().clamp(0, pageCount - 2);
  final a = (k * pageExtent).clamp(minScrollExtent, maxScrollExtent).toDouble();
  final b = ((k + 1) * pageExtent)
      .clamp(minScrollExtent, maxScrollExtent)
      .toDouble();
  if (b <= a) return k.toDouble();
  final result = k + (clamped - a) / (b - a);
  // Snap float noise at settled pages so p equals i exactly.
  final rounded = result.roundToDouble();
  return (result - rounded).abs() < 1e-9 ? rounded : result;
}

({double scale, double translateY}) _depthFor(
  double distance, {
  required bool reducedMotion,
}) {
  if (reducedMotion) return (scale: 1.0, translateY: 0.0);
  final d = distance.isFinite ? distance.abs().clamp(0.0, 1.0) : 0.0;
  return (scale: 1 - 0.04 * d, translateY: 6 * d);
}

/// Pages contain presentation only: hidden sizing copies never fetch data.
class HomeAccountsCarousel extends StatefulWidget {
  const HomeAccountsCarousel({
    super.key,
    required this.pages,
    required this.dataRevision,
  }) : assert(pages.length > 0);

  final List<HomeAccountCarouselPage> pages;
  final Object? dataRevision;

  @override
  State<HomeAccountsCarousel> createState() => _HomeAccountsCarouselState();
}

class _HomeAccountsCarouselState extends State<HomeAccountsCarousel>
    with AutomaticKeepAliveClientMixin<HomeAccountsCarousel> {
  @override
  bool get wantKeepAlive => true;
  static const _fraction = 0.94;
  static const _depthPaintAllowance = 8.0;
  late PageController _controller = _newController(0);
  String _selectedId = 'flex';
  int _generation = 0;

  PageController _newController(int index) => PageController(
    initialPage: index,
    viewportFraction: _fraction,
    keepPage: false,
  );

  int get _index => widget.pages.indexWhere((p) => p.id == _selectedId);

  @override
  void didUpdateWidget(HomeAccountsCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.pages.firstWhere(
      (p) => p.id == _selectedId,
      orElse: () => oldWidget.pages.first,
    );
    var target = _index;
    if (target < 0 ||
        (!previous.retainSelectionOnRefresh &&
            !identical(oldWidget.dataRevision, widget.dataRevision))) {
      target = 0;
    }
    final changedOrder = !listEquals(
      oldWidget.pages.map((p) => p.id).toList(),
      widget.pages.map((p) => p.id).toList(),
    );
    final reset = widget.pages[target].id != _selectedId;
    _selectedId = widget.pages[target].id;
    if (changedOrder || reset) {
      final oldController = _controller;
      _controller = _newController(target);
      _generation++;
      // Wait for the previous PageView to detach before disposing its owner.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => oldController.dispose(),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _move(int index) {
    if (!_controller.hasClients || index < 0 || index >= widget.pages.length) {
      return;
    }
    final position = _controller.position;
    if (!position.hasContentDimensions) return;
    // Page targets past maxScrollExtent overshoot and spring back.
    final target = math.min(
      index * position.viewportDimension * _fraction,
      position.maxScrollExtent,
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpTo(target);
    } else {
      _controller.animateTo(
        target,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  Widget _livePage(HomeAccountCarouselPage page) => ExcludeFocus(
    excluding: page.id != _selectedId,
    child: ExcludeSemantics(
      excluding: page.id != _selectedId,
      child: IgnorePointer(
        ignoring: page.id != _selectedId,
        child: KeyedSubtree(
          key: ValueKey('home-account-page:${page.id}'),
          child: page.child,
        ),
      ),
    ),
  );

  Widget _depthPage(
    PageController controller,
    List<HomeAccountCarouselPage> pages,
    int i,
    int fallbackIndex,
    bool reducedMotion,
    HomeAccountCarouselPage page,
  ) => AnimatedBuilder(
    animation: controller,
    child: _livePage(page),
    builder: (context, child) {
      var logical = fallbackIndex.toDouble();
      if (!reducedMotion && controller.hasClients) {
        final position = controller.position;
        if (position.hasPixels && position.hasContentDimensions) {
          logical = _logicalPageForPixels(
            pixels: position.pixels,
            viewportDimension: position.viewportDimension,
            minScrollExtent: position.minScrollExtent,
            maxScrollExtent: position.maxScrollExtent,
            pageCount: pages.length,
            fallback: logical,
          );
        }
      }
      final depth = _depthFor(
        (logical - i).abs(),
        reducedMotion: reducedMotion,
      );
      return Transform.translate(
        offset: Offset(0, depth.translateY),
        child: Transform.scale(
          scale: depth.scale,
          alignment: Alignment.topCenter,
          child: child,
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final pages = widget.pages;
    if (pages.length == 1) return _livePage(pages.first);
    final index = _index;
    final generation = _generation;
    final controller = _controller;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final colors = context.bocColors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            double gap(int i) => i == pages.length - 1 ? 0 : BocSpace.xs;
            return Stack(
              alignment: AlignmentDirectional.topStart,
              children: [
                SizedBox(width: constraints.maxWidth),
                for (var i = 0; i < pages.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(
                      bottom: _depthPaintAllowance,
                    ),
                    child: Visibility(
                      visible: false,
                      maintainSize: true,
                      maintainState: true,
                      maintainAnimation: true,
                      child: IgnorePointer(
                        child: ExcludeFocus(
                          child: ExcludeSemantics(
                            child: TickerMode(
                              enabled: false,
                              child: SizedBox(
                                width:
                                    constraints.maxWidth * _fraction - gap(i),
                                child: KeyedSubtree(
                                  key: ValueKey(
                                    'home-account-measure:${pages[i].id}',
                                  ),
                                  child: pages[i].child,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned.fill(
                  child: PageView.builder(
                    key: ValueKey(generation),
                    controller: controller,
                    padEnds: false,
                    itemCount: pages.length,
                    onPageChanged: (value) {
                      if (!mounted || generation != _generation) return;
                      setState(() => _selectedId = pages[value].id);
                    },
                    itemBuilder: (context, i) => Padding(
                      padding: EdgeInsetsDirectional.only(end: gap(i)),
                      child: Align(
                        alignment: AlignmentDirectional.topStart,
                        child: _depthPage(
                          controller,
                          pages,
                          i,
                          index,
                          reducedMotion,
                          pages[i],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: BocSpace.xxs),
        Semantics(
          container: true,
          explicitChildNodes: true,
          liveRegion: true,
          label:
              '${pages[index].label}, account ${index + 1} of ${pages.length}',
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Previous account',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: index == 0 ? null : () => _move(index - 1),
                icon: const Icon(IconsaxPlusLinear.arrow_left_2),
              ),
              ExcludeSemantics(
                child: pages.length > 7
                    ? Text('${index + 1} of ${pages.length}')
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < pages.length; i++)
                            Container(
                              width: 7,
                              height: 7,
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: i == index
                                    ? colors.textPrimary
                                    : colors.textDisabled,
                              ),
                            ),
                        ],
                      ),
              ),
              IconButton(
                tooltip: 'Next account',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: index == pages.length - 1
                    ? null
                    : () => _move(index + 1),
                icon: const Icon(IconsaxPlusLinear.arrow_right_3),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
