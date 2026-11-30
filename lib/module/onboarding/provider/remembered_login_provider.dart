import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../helper/biometric_login_storage.dart';
import '../../../helper/remembered_login_storage.dart';
import '../../../utils/auth_input.dart';
import '../../account/model/user_profile_model.dart';
import '../model/auth_enums.dart';
import '../model/auth_session.dart';
import '../model/remembered_login_profile.dart';
import 'auth_session_provider.dart';
import 'biometric_login_provider.dart';

/// The account remembered for the Login page. Holds no secret.
class RememberedLoginState {
  const RememberedLoginState({required this.isHydrating, this.profile});

  final bool isHydrating;
  final RememberedLoginProfile? profile;
}

final rememberedLoginProvider =
    NotifierProvider<RememberedLoginNotifier, RememberedLoginState>(
      RememberedLoginNotifier.new,
    );

/// Remembers the last signed-in customer's identity. Personalization is
/// optional, so storage failures are swallowed and never reach callers.
class RememberedLoginNotifier extends Notifier<RememberedLoginState> {
  /// Bumped by [forget]: a write queued under an older generation is dropped.
  int _generation = 0;

  /// Bumped whenever a save or [forget] sets the profile, so an older
  /// hydration result cannot replace it.
  int _revision = 0;

  /// Writes and clears run one at a time, in the order they were queued.
  Future<void> _writes = Future.value();
  Future<void>? _hydration;
  bool _disposed = false;

  RememberedLoginStorage get _storage =>
      ref.read(rememberedLoginStorageProvider);

  @override
  RememberedLoginState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _generation++;
    });
    Future.microtask(hydrate);
    return const RememberedLoginState(isHydrating: true);
  }

  /// Loads the remembered account, copying it once from a biometric
  /// enrollment saved before this record existed. Concurrent callers share
  /// one load.
  Future<void> hydrate() =>
      _hydration ??= _hydrate().whenComplete(() => _hydration = null);

  Future<void> _hydrate() async {
    if (_disposed) return;
    final generation = _generation;
    final revision = _revision;
    final storage = _storage;
    var profile = await storage.load();
    if (profile == null && _isCurrent(generation)) {
      profile = await _copyFromBiometric(storage, generation, revision);
    }
    if (_disposed) return;
    if (generation != _generation || revision != _revision) {
      // A save or forget already settled the profile.
      if (state.isHydrating) {
        state = RememberedLoginState(
          isHydrating: false,
          profile: state.profile,
        );
      }
      return;
    }
    state = RememberedLoginState(isHydrating: false, profile: profile);
  }

  Future<RememberedLoginProfile?> _copyFromBiometric(
    RememberedLoginStorage storage,
    int generation,
    int revision,
  ) async {
    if (await storage.isMigrated()) return null;
    final BiometricEnrollment? enrollment;
    try {
      enrollment = await ref
          .read(biometricLoginStorageProvider)
          .loadValidEnrollment();
    } catch (_) {
      await storage.markMigrated();
      return null;
    }
    if (enrollment == null) {
      await storage.markMigrated();
      return null;
    }
    final copy = RememberedLoginProfile.fromBiometric(enrollment.profile);
    if (!copy.isValid) {
      await storage.markMigrated();
      return null;
    }
    await _enqueue(() async {
      if (generation != _generation || revision != _revision) return;
      await storage.save(copy);
    });
    await storage.markMigrated();
    return copy;
  }

  /// Remembers the signed-in customer after their profile has loaded. Does
  /// nothing unless [profile] belongs to [session] and is still current when
  /// the write runs.
  Future<void> saveForSession(
    AuthSession session,
    UserOwnProfileData profile,
  ) async {
    if (_disposed) return;
    final rawIdentifier = switch (session.identifierType) {
      IdentifierType.email => session.email,
      IdentifierType.phoneNumber => session.phoneNumber,
      _ => null,
    };
    final firstName = profile.firstName?.trim() ?? '';
    if (session.userId != profile.userId || firstName.isEmpty) return;
    final remembered = RememberedLoginProfile(
      userId: session.userId,
      identifier: normalizeIdentifier(rawIdentifier ?? ''),
      identifierType: session.identifierType,
      firstName: firstName,
    );
    if (!remembered.isValid) return;

    final generation = _generation;
    final storage = _storage;
    await _enqueue(() async {
      if (!_isCurrent(generation) ||
          ref.read(authSessionProvider)?.userId != session.userId) {
        return;
      }
      await storage.save(remembered);
      if (!_isCurrent(generation)) return;
      _revision++;
      state = RememberedLoginState(isHydrating: false, profile: remembered);

      // Biometric login must not sign in to a different account than the
      // one the Login page greets.
      final enrollment = await ref
          .read(biometricLoginStorageProvider)
          .loadValidEnrollment();
      if (!_isCurrent(generation)) return;
      if (enrollment != null &&
          enrollment.profile.userId != remembered.userId) {
        await ref.read(biometricLoginProvider.notifier).forgetEnrollment();
      }
    });
  }

  /// Forgets the remembered account. A save queued before this call never
  /// writes after it. Never throws.
  Future<void> forget() async {
    if (_disposed) return;
    _generation++;
    _revision++;
    state = const RememberedLoginState(isHydrating: false);
    final storage = _storage;
    await _enqueue(storage.clear);
  }

  bool _isCurrent(int generation) => !_disposed && generation == _generation;

  /// Queues [operation] after every earlier write or clear. Its errors are
  /// swallowed so one failure cannot break the queue or reach callers.
  Future<void> _enqueue(Future<void> Function() operation) {
    final queued = _writes.then((_) => operation()).catchError((Object _) {});
    _writes = queued;
    return queued;
  }
}
