import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'shorebird_patch_controller.dart';

/// Shows code-push patch status above the app. It reserves its own space, so
/// it never covers a control, and the tree shape is the same whether it is
/// shown or hidden, so [child] never remounts when the status changes.
class ShorebirdPatchBanner extends ConsumerWidget {
  const ShorebirdPatchBanner({super.key, required this.child});

  final Widget child;

  static bool _visible(ShorebirdPatchState s) => switch (s.phase) {
    ShorebirdPatchPhase.downloading => true,
    ShorebirdPatchPhase.restartRequired => !s.dismissed,
    ShorebirdPatchPhase.failed => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(shorebirdPatchControllerProvider);
    final visible = _visible(state);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        visible ? _BannerContent(state: state) : const SizedBox.shrink(),
        Expanded(
          // The banner covers the top inset while shown.
          child: MediaQuery.removePadding(
            context: context,
            removeTop: visible,
            child: child,
          ),
        ),
      ],
    );
  }
}

class _BannerContent extends ConsumerWidget {
  const _BannerContent({required this.state});

  final ShorebirdPatchState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(shorebirdPatchControllerProvider.notifier);
    final colors = Theme.of(context).colorScheme;
    final style = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: colors.onSecondaryContainer);

    final String message;
    final Widget leading;
    Widget? action;
    switch (state.phase) {
      case ShorebirdPatchPhase.downloading:
        message = 'Downloading update…';
        leading = SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: colors.onSecondaryContainer,
          ),
        );
      case ShorebirdPatchPhase.restartRequired:
        message = 'Close and reopen Cheetah to finish updating';
        leading = Icon(
          IconsaxPlusLinear.refresh,
          size: 20,
          color: colors.onSecondaryContainer,
        );
        action = TextButton(
          onPressed: controller.dismiss,
          child: const Text('Dismiss'),
        );
      default:
        message = "Update couldn't download";
        leading = Icon(
          IconsaxPlusLinear.info_circle,
          size: 20,
          color: colors.onSecondaryContainer,
        );
        action = TextButton(
          onPressed: () => unawaited(controller.retry()),
          child: const Text('Retry'),
        );
    }

    final overlay =
        ThemeData.estimateBrightnessForColor(colors.secondaryContainer) ==
            Brightness.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: Material(
        color: colors.secondaryContainer,
        child: Padding(
          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  leading,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(message, style: style),
                    ),
                  ),
                  if (action != null) ...[const SizedBox(width: 8), action],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
