import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

import 'app_update_controller.dart';
import 'shorebird_patch_service.dart';
import 'update_policy.dart';

enum ShorebirdPatchPhase {
  unavailable,
  checking,
  current,
  downloading,
  restartRequired,
  failed,
}

class ShorebirdPatchState {
  const ShorebirdPatchState({
    required this.phase,
    this.failureReason,
    this.dismissed = false,
  });

  final ShorebirdPatchPhase phase;

  /// Set only while [phase] is [ShorebirdPatchPhase.failed].
  final UpdateFailureReason? failureReason;

  /// The banner was dismissed. Lasts for the process and never changes
  /// [phase].
  final bool dismissed;

  ShorebirdPatchState _to(
    ShorebirdPatchPhase phase, {
    UpdateFailureReason? failureReason,
  }) => ShorebirdPatchState(
    phase: phase,
    failureReason: failureReason,
    dismissed: dismissed,
  );
}

final shorebirdPatchControllerProvider =
    NotifierProvider<ShorebirdPatchController, ShorebirdPatchState>(
      ShorebirdPatchController.new,
    );

class ShorebirdPatchController extends Notifier<ShorebirdPatchState> {
  Future<void>? _inFlight;

  ShorebirdPatchService get _service => ref.read(shorebirdPatchServiceProvider);

  @override
  ShorebirdPatchState build() {
    _inFlight = null;
    if (!_service.isAvailable) {
      return const ShorebirdPatchState(phase: ShorebirdPatchPhase.unavailable);
    }
    // Adopt the operation started in main(). Scheduled so build() returns
    // before any state is written.
    Future.microtask(() {
      if (!ref.mounted || _inFlight != null) return;
      _inFlight = _run(adoptEarly: true).whenComplete(() => _inFlight = null);
    });
    return const ShorebirdPatchState(phase: ShorebirdPatchPhase.checking);
  }

  /// Single-flight: concurrent calls share one run. Never throws.
  Future<void> check() {
    final running = _inFlight;
    if (running != null) return running;
    final phase = state.phase;
    if (phase == ShorebirdPatchPhase.unavailable ||
        phase == ShorebirdPatchPhase.restartRequired) {
      return Future<void>.value();
    }
    // A patch never satisfies the store gate, and no new download starts
    // while it is up.
    final gate = ref.read(appUpdateControllerProvider).decision.kind;
    if (gate == UpdateKind.required) return Future<void>.value();
    return _inFlight = _run(
      adoptEarly: false,
    ).whenComplete(() => _inFlight = null);
  }

  /// Retries only after an unknown failure; other states are left alone.
  Future<void> retry() {
    final s = state;
    if (s.phase == ShorebirdPatchPhase.failed &&
        s.failureReason == UpdateFailureReason.unknown) {
      return check();
    }
    return _inFlight ?? Future<void>.value();
  }

  void dismiss() {
    final s = state;
    state = ShorebirdPatchState(
      phase: s.phase,
      failureReason: s.failureReason,
      dismissed: true,
    );
  }

  void _set(ShorebirdPatchPhase phase, {UpdateFailureReason? reason}) {
    if (!ref.mounted) return;
    state = state._to(phase, failureReason: reason);
  }

  Future<void> _run({required bool adoptEarly}) async {
    try {
      final service = _service;
      final early = adoptEarly ? service.earlyCheck : null;
      // A resume recheck keeps the visible phase, so the banner does not
      // flicker; only a failed banner gives way to checking.
      if (adoptEarly ||
          state.phase == ShorebirdPatchPhase.failed ||
          state.phase == ShorebirdPatchPhase.current) {
        _set(ShorebirdPatchPhase.checking);
      }
      final status = await (early ?? service.checkForUpdate());
      if (!ref.mounted) return;
      await _apply(
        status,
        download: early == null ? null : service.earlyDownload,
      );
    } on UpdateException catch (e) {
      _fail(e);
    } catch (_) {
      _set(ShorebirdPatchPhase.failed, reason: UpdateFailureReason.unknown);
    }
  }

  void _fail(UpdateException e) {
    if (e.reason == UpdateFailureReason.installFailed) {
      _set(ShorebirdPatchPhase.current);
    } else {
      _set(ShorebirdPatchPhase.failed, reason: e.reason);
    }
  }

  Future<void> _apply(UpdateStatus status, {Future<void>? download}) async {
    switch (status) {
      case UpdateStatus.upToDate:
        _set(ShorebirdPatchPhase.current);
      case UpdateStatus.unavailable:
        _set(ShorebirdPatchPhase.unavailable);
      case UpdateStatus.restartRequired:
        _set(ShorebirdPatchPhase.restartRequired);
      case UpdateStatus.outdated:
        _set(ShorebirdPatchPhase.downloading);
        await (download ?? _service.update());
        if (!ref.mounted) return;
        await _reconcile();
    }
  }

  /// update() returning is not proof: confirm a new patch is on disk, or
  /// recheck the status.
  Future<void> _reconcile() async {
    final service = _service;
    final next = await service.readNextPatch();
    final current = await service.readCurrentPatch();
    if (!ref.mounted) return;
    if (next != null && next.number != current?.number) {
      _set(ShorebirdPatchPhase.restartRequired);
      return;
    }
    switch (await service.checkForUpdate()) {
      case UpdateStatus.restartRequired:
        _set(ShorebirdPatchPhase.restartRequired);
      case UpdateStatus.upToDate:
        _set(ShorebirdPatchPhase.current);
      case UpdateStatus.outdated:
      case UpdateStatus.unavailable:
        _set(ShorebirdPatchPhase.failed, reason: UpdateFailureReason.unknown);
    }
  }
}
