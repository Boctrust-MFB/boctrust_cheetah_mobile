import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../module/app_flow/app_ui.dart' show BocBrandMark, PrimaryButton;
import '../support_contacts.dart';
import '../tokens.dart';
import 'security_access_controller.dart';
import 'security_policy.dart';

/// Sits above the app's navigator. Until a usable policy is active it shows
/// only the security shell; while blocked it shows the blocked screen. In
/// both cases [child], the navigator with every route and its providers'
/// listeners, is not in the tree at all, so nothing protected stays alive
/// underneath. Precedence: this gate, then the required-update gate, then
/// each route's own gates.
class SecurityRootGate extends ConsumerStatefulWidget {
  const SecurityRootGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<SecurityRootGate> createState() => _SecurityRootGateState();
}

class _SecurityRootGateState extends ConsumerState<SecurityRootGate>
    with WidgetsBindingObserver {
  bool _backgrounded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(ref.read(securityAccessProvider.notifier).start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgrounded = true;
    } else if (state == AppLifecycleState.resumed && _backgrounded) {
      _backgrounded = false;
      unawaited(ref.read(securityAccessProvider.notifier).refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(securityAccessProvider);
    return switch (access.phase) {
      SecurityPhase.ready => widget.child,
      SecurityPhase.booting => const _SecurityLoadingShell(),
      SecurityPhase.blocked => SecurityBlockedScreen(
        reason: access.blockReason,
      ),
    };
  }
}

class _SecurityLoadingShell extends StatelessWidget {
  const _SecurityLoadingShell();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Semantics(label: 'Loading', child: const BocBrandMark(size: 72)),
      ),
    );
  }
}

/// The fixed blocked screen: a neutral message, Retry, and the support
/// number compiled into the build. It never shows customer data or text
/// from the server.
class SecurityBlockedScreen extends ConsumerStatefulWidget {
  const SecurityBlockedScreen({required this.reason, super.key});

  final AccessReason? reason;

  @override
  ConsumerState<SecurityBlockedScreen> createState() =>
      _SecurityBlockedScreenState();
}

class _SecurityBlockedScreenState extends ConsumerState<SecurityBlockedScreen> {
  static const _retryCooldown = Duration(seconds: 5);
  bool _retrying = false;
  DateTime? _lastRetry;

  Future<void> _retry() async {
    final now = DateTime.now();
    final last = _lastRetry;
    if (_retrying || (last != null && now.difference(last) < _retryCooldown)) {
      return;
    }
    _lastRetry = now;
    setState(() => _retrying = true);
    try {
      await ref.read(securityAccessProvider.notifier).retry();
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (title, body, action) = switch (widget.reason) {
      AccessReason.userRestricted => (
        "This account can't use the app",
        'Please contact support for help with your account.',
        'Back to sign in',
      ),
      AccessReason.appLocked => (
        'The app is temporarily unavailable',
        "We're working on it. Please try again later.",
        'Try again',
      ),
      _ => (
        "We couldn't open the app",
        'Check your internet connection and try again.',
        'Try again',
      ),
    };
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(BocSpace.lg),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: BocBrandMark(size: 64)),
              const SizedBox(height: BocSpace.lg),
              Semantics(
                liveRegion: true,
                header: true,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                ),
              ),
              const SizedBox(height: BocSpace.sm),
              Text(
                body,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: BocSpace.lg),
              PrimaryButton(
                label: action,
                isLoading: _retrying,
                onPressed: _retrying ? null : _retry,
              ),
              const SizedBox(height: BocSpace.md),
              TextButton(
                onPressed: () => openSupportContact(
                  context,
                  Uri(scheme: 'tel', path: supportPhone),
                  "Couldn't open the phone app. Call $supportPhone.",
                ),
                child: Text('Call support: $supportPhone'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Builds [child] only while [permission] is allowed. When it is denied,
/// or becomes denied while the page is open, [child] is removed (its state
/// and listeners disposed) and a neutral page with Back takes its place.
class FeatureRouteGate extends ConsumerWidget {
  const FeatureRouteGate({
    required this.permission,
    required this.child,
    super.key,
  });

  final String? permission;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final permission = this.permission;
    final allowed =
        permission != null && ref.watch(securityPermissionProvider(permission));
    return allowed ? child : const FeatureDeniedScreen();
  }
}

class FeatureDeniedScreen extends StatelessWidget {
  const FeatureDeniedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(BocSpace.lg),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Semantics(
                liveRegion: true,
                header: true,
                child: Text(
                  "This isn't available right now",
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: BocSpace.sm),
              Text(
                'Please try again later. If you need help, call support on '
                '$supportPhone.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
