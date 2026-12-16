part of '../app_flow/app_ui.dart';

/// A controlled switch whose thumb squashes while pressed and glides when
/// [value] changes. It keeps no copy of [value]: a tap or drag only calls
/// [onChanged], and the thumb travels once the caller passes the new value.
/// Colours come from the theme's [SwitchThemeData]; a null [onChanged]
/// disables it. Geometry matches the Material 3 switch.
class BocSquashSwitch extends StatefulWidget {
  const BocSquashSwitch({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  State<BocSquashSwitch> createState() => _BocSquashSwitchState();
}

class _BocSquashSwitchState extends State<BocSquashSwitch>
    with TickerProviderStateMixin {
  static const _size = Size(60, 48);
  static const _trackSize = Size(52, 32);
  static const _inactiveThumbRadius = 8.0;
  static const _activeThumbRadius = 12.0;
  static const _overlayRadius = 20.0;

  /// Distance the thumb centre travels between off and on.
  static const _travel = 20.0;

  late final AnimationController _position;
  late final AnimationController _press;
  bool _held = false;
  bool _focused = false;
  bool _hovered = false;
  bool _reduceMotion = false;

  double get _target => widget.value ? 1 : 0;
  bool get _enabled => widget.onChanged != null;

  @override
  void initState() {
    super.initState();
    _position = AnimationController(
      vsync: this,
      duration: BocMotion.fast,
      value: _target,
    );
    _press = AnimationController(
      vsync: this,
      duration: BocMotion.press,
      reverseDuration: BocMotion.settle,
    );
  }

  @override
  void didUpdateWidget(BocSquashSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _moveToValue();
    if (!_enabled && _held) _release();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      _press
        ..stop()
        ..value = 0;
      if (_position.isAnimating) {
        _position
          ..stop()
          ..value = _target;
      }
    }
  }

  @override
  void dispose() {
    _position.dispose();
    _press.dispose();
    super.dispose();
  }

  /// Moves the thumb to [BocSquashSwitch.value], then returns it to a circle.
  void _moveToValue() {
    if (_reduceMotion) {
      _position.value = _target;
      _press.value = 0;
      return;
    }
    _position.animateTo(_target, curve: BocMotion.curve).then((_) {
      if (mounted && !_held) _settle();
    });
  }

  void _settle() => _press.animateBack(0, curve: BocMotion.curve);

  void _pressDown() {
    _held = true;
    if (!_reduceMotion) _press.animateTo(1, curve: BocMotion.curve);
  }

  /// Ends a press. The thumb stays squashed until the frame after release so
  /// a value the caller confirms in [BocSquashSwitch.onChanged] travels first.
  void _release() {
    _held = false;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted || _held || _position.isAnimating) return;
        if (_position.value != _target) {
          _moveToValue();
        } else {
          _settle();
        }
      })
      ..ensureVisualUpdate();
  }

  void _toggle() => widget.onChanged?.call(!widget.value);

  void _onDragUpdate(DragUpdateDetails details) {
    final delta = details.primaryDelta! / _travel;
    _position.value += switch (Directionality.of(context)) {
      TextDirection.rtl => -delta,
      TextDirection.ltr => delta,
    };
  }

  void _onDragEnd(DragEndDetails details) {
    final next = _position.value >= .5;
    if (next != widget.value) widget.onChanged?.call(next);
    setState(_release);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final switchTheme = SwitchTheme.of(context);
    final enabled = _enabled;
    final states = <WidgetState>{
      if (!enabled) WidgetState.disabled,
      if (_held) WidgetState.pressed,
      if (_focused) WidgetState.focused,
      if (_hovered) WidgetState.hovered,
    };
    final on = {...states, WidgetState.selected};
    Color resolve(
      WidgetStateProperty<Color?>? themed,
      Set<WidgetState> states,
      Color fallback,
    ) => themed?.resolve(states) ?? fallback;

    // Material's overlay chain: theme overlay, else a pressed halo in the
    // thumb colour, else the Material 3 default for the state.
    final current = widget.value ? on : states;
    Color fallbackOverlay(double alpha) =>
        (widget.value ? scheme.primary : scheme.onSurface).withValues(
          alpha: alpha,
        );
    final overlay = _held
        ? switchTheme.overlayColor?.resolve(current) ??
              switchTheme.thumbColor
                  ?.resolve(current)
                  ?.withAlpha(kRadialReactionAlpha) ??
              fallbackOverlay(.1)
        : _focused
        ? resolve(switchTheme.overlayColor, current, fallbackOverlay(.1))
        : _hovered
        ? resolve(switchTheme.overlayColor, current, fallbackOverlay(.08))
        : Colors.transparent;

    final painter = _SquashSwitchPainter(
      position: _position,
      press: _press,
      textDirection: Directionality.of(context),
      inactiveTrack: resolve(
        switchTheme.trackColor,
        states,
        scheme.surfaceContainerHighest,
      ),
      activeTrack: resolve(switchTheme.trackColor, on, scheme.primary),
      inactiveOutline: resolve(
        switchTheme.trackOutlineColor,
        states,
        scheme.outline,
      ),
      activeOutline: resolve(
        switchTheme.trackOutlineColor,
        on,
        Colors.transparent,
      ),
      inactiveThumb: resolve(switchTheme.thumbColor, states, scheme.outline),
      activeThumb: resolve(switchTheme.thumbColor, on, scheme.onPrimary),
      overlay: overlay,
    );

    return Semantics(
      toggled: widget.value,
      enabled: enabled,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => _toggle(),
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => setState(_pressDown) : null,
          onTap: enabled
              ? () {
                  _toggle();
                  setState(_release);
                }
              : null,
          onTapCancel: enabled ? () => setState(_release) : null,
          onHorizontalDragStart: enabled
              ? (_) => setState(() {
                  _position.stop();
                  _pressDown();
                })
              : null,
          onHorizontalDragUpdate: enabled ? _onDragUpdate : null,
          onHorizontalDragEnd: enabled ? _onDragEnd : null,
          onHorizontalDragCancel: enabled ? () => setState(_release) : null,
          child: CustomPaint(size: _size, painter: painter),
        ),
      ),
    );
  }
}

class _SquashSwitchPainter extends CustomPainter {
  _SquashSwitchPainter({
    required this.position,
    required this.press,
    required this.textDirection,
    required this.inactiveTrack,
    required this.activeTrack,
    required this.inactiveOutline,
    required this.activeOutline,
    required this.inactiveThumb,
    required this.activeThumb,
    required this.overlay,
  }) : super(repaint: Listenable.merge([position, press]));

  final Animation<double> position;
  final Animation<double> press;
  final TextDirection textDirection;
  final Color inactiveTrack;
  final Color activeTrack;
  final Color inactiveOutline;
  final Color activeOutline;
  final Color inactiveThumb;
  final Color activeThumb;
  final Color overlay;

  @override
  void paint(Canvas canvas, Size size) {
    final t = position.value;
    final p = press.value;
    final visual = textDirection == TextDirection.rtl ? 1 - t : t;
    final track = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: _BocSquashSwitchState._trackSize.width,
      height: _BocSquashSwitchState._trackSize.height,
    );
    final trackShape = RRect.fromRectAndRadius(
      track,
      Radius.circular(track.height / 2),
    );
    canvas.drawRRect(
      trackShape,
      Paint()..color = Color.lerp(inactiveTrack, activeTrack, t)!,
    );
    final outline = Color.lerp(inactiveOutline, activeOutline, t)!;
    if (outline.a > 0) {
      canvas.drawRRect(
        trackShape.deflate(1),
        Paint()
          ..color = outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }

    final center = Offset(
      track.left + track.height / 2 + visual * _BocSquashSwitchState._travel,
      track.center.dy,
    );
    if (overlay.a > 0) {
      canvas.drawCircle(
        center,
        _BocSquashSwitchState._overlayRadius,
        Paint()..color = overlay,
      );
    }
    final diameter =
        2 *
        ui.lerpDouble(
          _BocSquashSwitchState._inactiveThumbRadius,
          _BocSquashSwitchState._activeThumbRadius,
          t,
        )!;
    canvas.drawOval(
      Rect.fromCenter(
        center: center,
        width: diameter * ui.lerpDouble(1, BocMotion.switchPressScaleX, p)!,
        height: diameter * ui.lerpDouble(1, BocMotion.switchPressScaleY, p)!,
      ),
      Paint()..color = Color.lerp(inactiveThumb, activeThumb, t)!,
    );
  }

  @override
  bool shouldRepaint(_SquashSwitchPainter old) =>
      old.textDirection != textDirection ||
      old.inactiveTrack != inactiveTrack ||
      old.activeTrack != activeTrack ||
      old.inactiveOutline != inactiveOutline ||
      old.activeOutline != activeOutline ||
      old.inactiveThumb != inactiveThumb ||
      old.activeThumb != activeThumb ||
      old.overlay != overlay ||
      old.position != position ||
      old.press != press;
}
