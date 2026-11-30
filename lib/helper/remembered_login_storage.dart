import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../module/onboarding/model/remembered_login_profile.dart';
import 'secure_storage.dart';

final rememberedLoginStorageProvider = Provider<RememberedLoginStorage>(
  (ref) => RememberedLoginStorage(ref.watch(secureStorageProvider)),
);

/// The one account remembered for the Login page. Holds no secret.
class RememberedLoginStorage {
  RememberedLoginStorage(this._storage);

  final SecureStorage _storage;

  /// Returns the remembered account, or null when none is saved. A read that
  /// fails or holds an invalid record clears it.
  Future<RememberedLoginProfile?> load() async {
    try {
      final raw = await _storage.readRememberedLogin();
      if (raw == null) return null;
      final json = jsonDecode(raw);
      if (json is! Map) throw const FormatException();
      return RememberedLoginProfile.fromJson(Map<String, Object?>.from(json));
    } catch (_) {
      await _clearQuietly();
      return null;
    }
  }

  /// Replaces the remembered account. Throws [ArgumentError] for an invalid
  /// profile before anything is written.
  Future<void> save(RememberedLoginProfile profile) async {
    if (!profile.isValid) {
      throw ArgumentError('The login profile is not valid.');
    }
    await _storage.writeRememberedLogin(jsonEncode(profile.toJson()));
  }

  Future<void> clear() => _storage.deleteRememberedLogin();

  Future<void> _clearQuietly() async {
    try {
      await _storage.deleteRememberedLogin();
    } catch (_) {}
  }
}
