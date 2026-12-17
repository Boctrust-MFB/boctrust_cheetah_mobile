part of '../app_flow/app_ui.dart';

/// An overflow button whose menu grows out of its trigger: it fades in while
/// scaling up from the point of the menu nearest the trigger, and fades out
/// with a slight shrink. The trigger owns the menu: [onSelected] runs once,
/// after the menu has closed and left the screen, while dismissal (outside
/// tap, Escape, Back) selects nothing. Back closes an open menu rather than
/// leaving the page.
class BocOriginMenuButton<T> extends StatefulWidget {
  const BocOriginMenuButton({
    required this.tooltip,
    required this.items,
    required this.onSelected,
    this.icon,
    super.key,
  });

  final String tooltip;

  /// Rows in order. A destructive row reads in the error colour, set apart
  /// from the rows above it by a divider.
  final List<({T value, String label, bool destructive})> items;
  final ValueChanged<T> onSelected;

  /// Defaults to the Iconsax overflow glyph.
  final Widget? icon;

  @override
  State<BocOriginMenuButton<T>> createState() => _BocOriginMenuButtonState<T>();
}

class _BocOriginMenuButtonState<T> extends State<BocOriginMenuButton<T>>
    with SingleTickerProviderStateMixin {
  final _menu = MenuController();
  final _triggerFocus = FocusNode(debugLabel: 'BocOriginMenuButton trigger');
  final _menuFocus = FocusScopeNode(debugLabel: 'BocOriginMenuButton menu');
  late final AnimationController _motion;

  /// The anchor's hide callback, held while the exit runs.
  VoidCallback? _hide;
  ({T value})? _selection;
  bool _restoreFocus = false;

  /// Lets Back close the menu: the route pops this entry instead of the
  /// page, and no PopScope on the page hears a blocked pop.
  LocalHistoryEntry? _backEntry;

  bool get _closing => _hide != null;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(
      vsync: this,
      duration: BocMotion.fast,
      reverseDuration: BocMotion.menuExit,
    )..addStatusListener(_onMotionStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!MediaQuery.disableAnimationsOf(context) || !_motion.isAnimating) {
      return;
    }
    _motion.stop();
    if (_closing) {
      // Hiding the overlay and dispatching can't happen mid-build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _closing) _finishClose();
      });
    } else {
      _motion.value = 1;
    }
  }

  @override
  void dispose() {
    // A disposed trigger completes with nothing selected.
    _dropBackEntry();
    _motion.dispose();
    _triggerFocus.dispose();
    _menuFocus.dispose();
    super.dispose();
  }

  void _toggle() => _menu.isOpen ? _menu.close() : _menu.open();

  void _onOpenRequested(Offset? position, VoidCallback showOverlay) {
    // An open (or still closing) menu stays the only one.
    if (_menu.isOpen) return;
    showOverlay();
    _addBackEntry();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = 1;
    } else {
      _motion.forward(from: 0);
    }
  }

  void _onCloseRequested(VoidCallback hideOverlay) {
    if (!_menu.isOpen) {
      hideOverlay();
      return;
    }
    if (_closing) return;
    _restoreFocus = _menuFocus.hasFocus;
    _hide = hideOverlay;
    if (!mounted || MediaQuery.disableAnimationsOf(context)) {
      _finishClose();
      return;
    }
    // Rebuilds the overlay so it stops taking input during the exit.
    setState(() {});
    _motion.reverse();
  }

  void _onMotionStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && _closing) _finishClose();
  }

  void _finishClose() {
    final hide = _hide;
    final selection = _selection;
    _hide = null;
    _selection = null;
    hide?.call();
    _dropBackEntry();
    if (_restoreFocus) _triggerFocus.requestFocus();
    _restoreFocus = false;
    // Only an action still offered is dispatched.
    if (selection != null &&
        mounted &&
        widget.items.any((item) => item.value == selection.value)) {
      widget.onSelected(selection.value);
    }
  }

  void _select(T value) {
    if (_closing || !_menu.isOpen) return;
    _selection = (value: value);
    _menu.close();
  }

  void _addBackEntry() {
    final route = ModalRoute.of(context);
    if (_backEntry != null || route == null) return;
    final entry = _backEntry = LocalHistoryEntry(
      impliesAppBarDismissal: false,
      onRemove: _onBack,
    );
    route.addLocalHistoryEntry(entry);
  }

  void _onBack() {
    // Null when this state removed the entry itself.
    if (_backEntry == null) return;
    _backEntry = null;
    _menu.close();
  }

  void _dropBackEntry() {
    final entry = _backEntry;
    _backEntry = null;
    entry?.remove();
  }

  Widget _buildOverlay(BuildContext context, RawMenuOverlayInfo info) {
    final colors = context.bocColors;
    final theme = Theme.of(context);
    final highContrast = MediaQuery.highContrastOf(context);
    final radius = BorderRadius.circular(BocRadius.sm);
    final rows = <Widget>[];
    for (final (index, item) in widget.items.indexed) {
      if (item.destructive && index > 0) {
        rows.add(const Divider(height: BocSpace.md));
      }
      rows.add(
        MenuItemButton(
          autofocus: index == 0,
          // The anchor here is a RawMenuAnchor, so closing is done in
          // [_select]; a MenuItemButton only closes a MenuAnchor.
          closeOnActivate: false,
          style: MenuItemButton.styleFrom(
            minimumSize: const Size(_OriginMenuLayout.minWidth, 48),
            foregroundColor: item.destructive ? colors.errorText : null,
          ),
          onPressed: () => _select(item.value),
          child: Text(item.label),
        ),
      );
    }
    return _OriginMenuOverlay(
      anchor: info.anchorRect,
      animation: _motion,
      closing: _closing,
      child: TapRegion(
        groupId: info.tapRegionGroupId,
        consumeOutsideTaps: true,
        onTapOutside: (_) => _menu.close(),
        child: IgnorePointer(
          ignoring: _closing,
          child: FocusScope(
            node: _menuFocus,
            child: Semantics(
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: MaterialLocalizations.of(context).popupMenuLabel,
              // The shadows sit outside the clip; the panel's fade and scale
              // carry them, and their blur never changes.
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  boxShadow: bocSurfaceShadows(
                    BocSurfaceElevation.floating,
                    brightness: theme.brightness,
                    highContrast: highContrast,
                  ),
                ),
                // One radius for the fill, edge, clip and ink.
                child: Material(
                  color: theme.colorScheme.surfaceContainer,
                  shape: RoundedRectangleBorder(
                    borderRadius: radius,
                    side: BorderSide(
                      width: highContrast ? 2 : 1,
                      color: bocDecorativeEdge(
                        brightness: theme.brightness,
                        highContrast: highContrast,
                        border: colors.border,
                      ),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: IntrinsicWidth(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        vertical: BocSpace.xs,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: rows,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RawMenuAnchor(
      controller: _menu,
      childFocusNode: _triggerFocus,
      consumeOutsideTaps: true,
      onOpenRequested: _onOpenRequested,
      onCloseRequested: _onCloseRequested,
      overlayBuilder: _buildOverlay,
      child: IconButton(
        focusNode: _triggerFocus,
        tooltip: widget.tooltip,
        icon: widget.icon ?? const Icon(IconsaxPlusLinear.more),
        onPressed: _toggle,
      ),
    );
  }
}

/// Places the menu against its trigger inside the safe area, above the
/// keyboard. Insets come from the view: the app bar's own MediaQuery has
/// lost the bottom padding. A metrics change re-places the menu at once,
/// with no animation.
class _OriginMenuOverlay extends StatefulWidget {
  const _OriginMenuOverlay({
    required this.anchor,
    required this.animation,
    required this.closing,
    required this.child,
  });

  final Rect anchor;
  final Animation<double> animation;
  final bool closing;
  final Widget child;

  @override
  State<_OriginMenuOverlay> createState() => _OriginMenuOverlayState();
}

class _OriginMenuOverlayState extends State<_OriginMenuOverlay>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final view = MediaQueryData.fromView(View.of(context));
    final padding = view.viewPadding;
    final insets = view.viewInsets;
    final safe = EdgeInsets.fromLTRB(
      math.max(padding.left, insets.left) + BocSpace.xs,
      math.max(padding.top, insets.top) + BocSpace.xs,
      math.max(padding.right, insets.right) + BocSpace.xs,
      math.max(padding.bottom, insets.bottom) + BocSpace.xs,
    );
    // The old PopupRoute barrier blocked semantics beneath it; so does this.
    return BlockSemantics(
      child: Flow(
        delegate: _OriginMenuLayout(
          anchor: widget.anchor,
          safe: safe,
          direction: Directionality.of(context),
          animation: widget.animation,
          closing: widget.closing,
        ),
        children: [widget.child],
      ),
    );
  }
}

/// Opens below the trigger, or above it when there is more room there, and
/// away from the trigger's start edge unless that overflows. Height is
/// capped by the larger side, so a long menu scrolls inside. The scale pivot
/// is the trigger's centre clamped to the placed menu.
class _OriginMenuLayout extends FlowDelegate {
  _OriginMenuLayout({
    required this.anchor,
    required this.safe,
    required this.direction,
    required this.animation,
    required this.closing,
  }) : super(repaint: animation);

  static const minWidth = 112.0;
  static const maxWidth = 280.0;

  final Rect anchor;
  final EdgeInsets safe;
  final TextDirection direction;
  final Animation<double> animation;
  final bool closing;

  Rect _area(Size size) => safe.deflateRect(Offset.zero & size);

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) {
    final area = _area(constraints.biggest);
    final width = math.max(0.0, math.min(maxWidth, area.width));
    final room = math.max(area.bottom - anchor.bottom, anchor.top - area.top);
    return BoxConstraints(
      minWidth: math.min(minWidth, width),
      maxWidth: width,
      maxHeight: math.max(0.0, room),
    );
  }

  @override
  void paintChildren(FlowPaintingContext context) {
    final size = context.getChildSize(0)!;
    final area = _area(context.size);
    final below = area.bottom - anchor.bottom;
    final above = anchor.top - area.top;
    final top = size.height <= below || below >= above
        ? anchor.bottom
        : anchor.top - size.height;
    final left = switch (direction) {
      TextDirection.ltr =>
        anchor.left + size.width <= area.right
            ? anchor.left
            : anchor.right - size.width,
      TextDirection.rtl =>
        anchor.right - size.width >= area.left
            ? anchor.right - size.width
            : anchor.left,
    };
    final menu =
        Offset(
          left.clamp(area.left, math.max(area.left, area.right - size.width)),
          top.clamp(area.top, math.max(area.top, area.bottom - size.height)),
        ) &
        size;
    final pivot =
        Offset(
          anchor.center.dx.clamp(menu.left, menu.right),
          anchor.center.dy.clamp(menu.top, menu.bottom),
        ) -
        menu.topLeft;
    final t = BocMotion.curve.transform(animation.value);
    final from = closing ? BocMotion.menuExitScale : BocMotion.menuStartScale;
    final scale = ui.lerpDouble(from, 1, t)!;
    final transform =
        Matrix4.translationValues(menu.left + pivot.dx, menu.top + pivot.dy, 0)
          ..scaleByDouble(scale, scale, 1, 1)
          ..translateByDouble(-pivot.dx, -pivot.dy, 0, 1);
    context.paintChild(0, transform: transform, opacity: t);
  }

  @override
  bool shouldRelayout(_OriginMenuLayout oldDelegate) =>
      anchor != oldDelegate.anchor || safe != oldDelegate.safe;

  @override
  bool shouldRepaint(_OriginMenuLayout oldDelegate) =>
      anchor != oldDelegate.anchor ||
      safe != oldDelegate.safe ||
      direction != oldDelegate.direction ||
      animation != oldDelegate.animation ||
      closing != oldDelegate.closing;
}
