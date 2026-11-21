import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

/// Thin wrapper around [ShorebirdUpdater]. Check and update always use the
/// same track, so a check never reports a patch that update would not fetch.
class ShorebirdPatchService {
  ShorebirdPatchService({ShorebirdUpdater? updater})
    : _updater = updater ?? ShorebirdUpdater();

  static const track = UpdateTrack.stable;

  final ShorebirdUpdater _updater;

  /// The early check started by [startEarly], if any. Awaiting it rethrows
  /// the check's error.
  Future<UpdateStatus>? earlyCheck;

  /// The early download (runs [update] only when the check said `outdated`),
  /// if any. Awaiting it rethrows an [UpdateException].
  Future<void>? earlyDownload;

  /// False unless the build was made with `shorebird release` or
  /// `shorebird preview` (debug, profile, `flutter run`, plain `flutter build`,
  /// and web are all false).
  bool get isAvailable => _updater.isAvailable;

  Future<UpdateStatus> checkForUpdate() =>
      _updater.checkForUpdate(track: track);

  Future<void> update() => _updater.update(track: track);

  Future<Patch?> readCurrentPatch() => _updater.readCurrentPatch();

  Future<Patch?> readNextPatch() => _updater.readNextPatch();

  /// Starts check-then-download without awaiting it. Call at the top of
  /// `main()`; it never blocks startup. Does nothing when [isAvailable] is
  /// false, and a second call starts nothing.
  void startEarly() {
    if (earlyCheck != null || !isAvailable) return;
    debugPrint('[shorebird] early check started');
    final check = checkForUpdate();
    final download = check.then((status) {
      if (status == UpdateStatus.outdated) return update();
    });
    // No-op listeners: an unawaited error is not an unhandled zone error,
    // while a later `await` still receives it.
    check.ignore();
    download.ignore();
    earlyCheck = check;
    earlyDownload = download;
  }
}

/// The single process-wide instance, shared by `main()` and the controller.
final shorebirdPatchService = ShorebirdPatchService();

final shorebirdPatchServiceProvider = Provider<ShorebirdPatchService>(
  (ref) => shorebirdPatchService,
);
