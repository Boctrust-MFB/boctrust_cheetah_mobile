part of '../app_flow/app_ui.dart';

/// A faint 1 px edge for an opaque surface that opts in: navy ink at .10 on
/// light, white at .12 on dark, or [accent] at .20 on an explicitly tinted
/// card. High contrast keeps the solid border role instead.
///
/// Decorative only: input, focus, selection, warning and error boundaries
/// keep their solid semantic colours.
Color bocDecorativeEdge({
  required Brightness brightness,
  required bool highContrast,
  Color? accent,
}) {
  if (highContrast) {
    return switch (brightness) {
      Brightness.light => BocSemanticColors.light.highContrast().border,
      Brightness.dark => BocSemanticColors.dark.highContrast().border,
    };
  }
  // Sets the alpha rather than scaling one already in the accent.
  if (accent != null) return accent.withValues(alpha: 0.20);
  return switch (brightness) {
    Brightness.light => BocColors.navy.withValues(alpha: 0.10),
    Brightness.dark => Colors.white.withValues(alpha: 0.12),
  };
}

/// How far a surface sits above the page.
enum BocSurfaceElevation {
  /// List rows and inset panels: no shadow.
  flat,

  /// A routine raised card that opts in.
  card,

  /// Menus and dialogs.
  floating,
}

/// A short contact shadow over a broad ambient one, or none for a flat
/// surface or under high contrast. Paint them outside the surface's clip, and
/// never animate them.
List<BoxShadow> bocSurfaceShadows(
  BocSurfaceElevation elevation, {
  required Brightness brightness,
  required bool highContrast,
}) {
  if (highContrast) return const [];
  final dark = brightness == Brightness.dark;
  return switch (elevation) {
    BocSurfaceElevation.flat => const [],
    BocSurfaceElevation.card => dark ? _cardShadowsDark : _cardShadowsLight,
    BocSurfaceElevation.floating =>
      dark ? _floatingShadowsDark : _floatingShadowsLight,
  };
}

const _cardShadowsLight = [
  BoxShadow(
    color: Color.fromRGBO(0, 0, 0, 0.06),
    offset: Offset(0, 1),
    blurRadius: 2,
  ),
  BoxShadow(
    color: Color.fromRGBO(0, 0, 0, 0.04),
    offset: Offset(0, 4),
    blurRadius: 12,
  ),
];

const _cardShadowsDark = [
  BoxShadow(
    color: Color.fromRGBO(0, 0, 0, 0.16),
    offset: Offset(0, 1),
    blurRadius: 2,
  ),
  BoxShadow(
    color: Color.fromRGBO(0, 0, 0, 0.10),
    offset: Offset(0, 4),
    blurRadius: 12,
  ),
];

const _floatingShadowsLight = [
  BoxShadow(
    color: Color.fromRGBO(0, 0, 0, 0.10),
    offset: Offset(0, 2),
    blurRadius: 4,
  ),
  BoxShadow(
    color: Color.fromRGBO(0, 0, 0, 0.08),
    offset: Offset(0, 8),
    blurRadius: 24,
  ),
];

const _floatingShadowsDark = [
  BoxShadow(
    color: Color.fromRGBO(0, 0, 0, 0.24),
    offset: Offset(0, 2),
    blurRadius: 4,
  ),
  BoxShadow(
    color: Color.fromRGBO(0, 0, 0, 0.16),
    offset: Offset(0, 8),
    blurRadius: 24,
  ),
];
