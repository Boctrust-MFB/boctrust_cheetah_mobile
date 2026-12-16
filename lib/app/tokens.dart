import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// 4-pt spacing scale. Screens use these instead of raw paddings.
abstract final class BocSpace {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;

  /// Page side padding.
  static const gutter = md;

  /// Gap between page sections.
  static const sectionGap = lg;
  static const cardPadding = md;

  /// Minimum tappable size on every control.
  static const minTouch = 48.0;
}

abstract final class BocRadius {
  /// OTP and PIN cells, small tags.
  static const xs = 8.0;

  /// Buttons, fields, keypad keys, segmented controls.
  static const sm = 12.0;

  /// Cards, the wallet card and grouped lists.
  static const md = 16.0;

  /// Bottom-sheet top corners.
  static const lg = 24.0;
  static const pill = 999.0;

  /// Radius of a child inset [inset] from a parent with [outerRadius].
  static double inset(double outerRadius, double inset) =>
      math.max(0, outerRadius - inset);
}

abstract final class BocMotion {
  /// Toggles and chips.
  static const fast = Duration(milliseconds: 150);

  /// Pages and sheets.
  static const normal = Duration(milliseconds: 250);
  static const curve = Curves.easeOutCubic;

  /// Menu exit.
  static const menuExit = Duration(milliseconds: 100);

  /// Press-down feedback.
  static const press = Duration(milliseconds: 80);

  /// Settle after release.
  static const settle = Duration(milliseconds: 100);

  /// Blur sigma for changing icon glyphs.
  static const iconBlurSigma = 2.0;
  static const menuStartScale = .97;
  static const menuExitScale = .99;
  static const switchPressScaleX = 1.10;
  static const switchPressScaleY = .92;
}
