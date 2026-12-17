part of '../app_flow/app_ui.dart';

/// How much weight a modal's decision carries; picks its scrim strength.
enum BocModalEmphasis {
  /// Ordinary sheets and dialogs.
  routine,

  /// PIN/OTP, biometric setup, security, freeze and delete confirmations.
  consequential,
}

/// Staged-focus scrim policy: the route's own barrier is tinted navy so the
/// active decision feels closer. It fades with the route's existing
/// animation; no extra scrim, blur or timing is added.
abstract final class BocStagedFocus {
  static const double routineOpacity = 0.24;
  static const double consequentialOpacity = 0.32;

  static Color barrierColor(BocModalEmphasis emphasis) =>
      BocColors.navy.withValues(
        alpha: switch (emphasis) {
          BocModalEmphasis.routine => routineOpacity,
          BocModalEmphasis.consequential => consequentialOpacity,
        },
      );
}
