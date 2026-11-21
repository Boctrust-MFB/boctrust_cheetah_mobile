import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'shorebird_patch_controller.dart';

/// Creates the patch controller at startup and rechecks on a true foreground
/// return. Coalescing comes from the controller's single flight.
class ShorebirdPatchScope extends ConsumerStatefulWidget {
  const ShorebirdPatchScope({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ShorebirdPatchScope> createState() =>
      _ShorebirdPatchScopeState();
}

class _ShorebirdPatchScopeState extends ConsumerState<ShorebirdPatchScope>
    with WidgetsBindingObserver {
  bool _backgrounded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Start adopting the early operation before the banner first reads it.
    ref.read(shorebirdPatchControllerProvider);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A biometric prompt only makes the app inactive; that is not a return.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgrounded = true;
    } else if (state == AppLifecycleState.resumed && _backgrounded) {
      _backgrounded = false;
      unawaited(ref.read(shorebirdPatchControllerProvider.notifier).check());
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
