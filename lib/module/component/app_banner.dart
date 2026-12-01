import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../../app/colors.dart';
import '../../app/navigators.dart';
import '../../app/tokens.dart';

enum AppBannerTone { success, error, info }

OverlayEntry? _entry;
Timer? _timer;

void _removeBanner() {
  _timer?.cancel();
  _timer = null;
  final entry = _entry;
  _entry = null;
  if (entry == null) return;
  if (entry.mounted) {
    entry.remove();
    entry.dispose();
  }
}

/// Shows [message] as a themed banner above every route, replacing any banner
/// already on screen. Errors stay longer than success and info messages.
void showAppBanner(String message, {required AppBannerTone tone}) {
  final text = message.trim();
  if (text.isEmpty) return;
  final overlay = rootNavigatorKey.currentState?.overlay;
  if (overlay == null) return;

  _removeBanner();

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => _AppBanner(
      message: text,
      tone: tone,
      onDismiss: () {
        if (identical(_entry, entry)) _removeBanner();
      },
      // The tree can be torn down without the entry being removed; make sure
      // the timer never outlives it.
      onDispose: () {
        if (identical(_entry, entry)) {
          _timer?.cancel();
          _timer = null;
        }
      },
    ),
  );
  _entry = entry;
  overlay.insert(entry);

  final view = View.of(overlay.context);
  SemanticsService.sendAnnouncement(
    view,
    text,
    Directionality.of(overlay.context),
    assertiveness: tone == AppBannerTone.error
        ? Assertiveness.assertive
        : Assertiveness.polite,
  );

  _timer = Timer(
    tone == AppBannerTone.error
        ? const Duration(seconds: 5)
        : const Duration(seconds: 3),
    _removeBanner,
  );
}

class _AppBanner extends StatefulWidget {
  const _AppBanner({
    required this.message,
    required this.tone,
    required this.onDismiss,
    required this.onDispose,
  });

  final String message;
  final AppBannerTone tone;
  final VoidCallback onDismiss;
  final VoidCallback onDispose;

  @override
  State<_AppBanner> createState() => _AppBannerState();
}

class _AppBannerState extends State<_AppBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: BocMotion.normal,
  );
  late final CurvedAnimation _curved = CurvedAnimation(
    parent: _controller,
    curve: BocMotion.curve,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    widget.onDispose();
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final (icon, foreground, container) = switch (widget.tone) {
      AppBannerTone.success => (
        IconsaxPlusLinear.tick_circle,
        colors.successText,
        colors.successContainer,
      ),
      AppBannerTone.error => (
        IconsaxPlusLinear.warning_2,
        colors.errorText,
        colors.errorContainer,
      ),
      AppBannerTone.info => (
        IconsaxPlusLinear.info_circle,
        colors.info,
        colors.infoContainer,
      ),
    };

    return Align(
      alignment: Alignment.topCenter,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(BocSpace.md),
          child: FadeTransition(
            opacity: _curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, -0.5),
                end: Offset.zero,
              ).animate(_curved),
              child: Material(
                color: container,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(BocRadius.md),
                  side: BorderSide(color: colors.border),
                ),
                child: Semantics(
                  onTapHint: 'Dismiss',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(BocRadius.md),
                    onTap: widget.onDismiss,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: BocSpace.md,
                        vertical: BocSpace.sm,
                      ),
                      child: Row(
                        children: [
                          Icon(icon, color: foreground, size: 20),
                          const SizedBox(width: BocSpace.sm),
                          Expanded(
                            child: Text(
                              widget.message,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: foreground),
                            ),
                          ),
                        ],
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
}
