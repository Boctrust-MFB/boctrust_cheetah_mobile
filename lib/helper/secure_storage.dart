import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../app/services.dart';
import '../module/onboarding/model/auth_session.dart';
import '../module/savings/model/savings_reminder.dart';

final secureStorageProvider = Provider<SecureStorage>((ref) => SecureStorage());

enum StoredSessionStatus { absent, valid, invalid, expired }

/// The four keys that make up one biometric enrollment.
enum BiometricStorageKey { enabled, profile, identifier, password }

/// Separate key set for biometric transfer approval; never shared with login.
enum BiometricTransferStorageKey { enabled, userId, pin }

typedef StoredSessionResult = ({
  StoredSessionStatus status,
  AuthSession? session,
});

class SecureStorage {
  SecureStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  String get _prefix => Env.secureStorageNamespace;
  String get accessTokenKey => '$_prefix.access_token';
  String get authSessionKey => '$_prefix.auth_session';
  String get deviceTokenKey => '$_prefix.device_token';

  static const _legacyKeys = <String>[
    'boctrust.access_token',
    'boctrust.refresh_token',
    'boctrust.biometric_credentials',
    'boctrust.transaction_pin_metadata',
    'boctrust.profile_cache',
  ];

  Future<void> deleteLegacySessionKeys() async {
    for (final key in _legacyKeys) {
      await _storage.delete(key: key);
    }
  }

  Future<void> writeSession(AuthSession session) async {
    try {
      await _storage.write(
        key: authSessionKey,
        value: jsonEncode(session.metadata.toJson()),
      );
      await _storage.write(key: accessTokenKey, value: session.accessToken);
    } catch (_) {
      await clearAuthSession();
      rethrow;
    }
  }

  Future<StoredSessionResult> readSessionResult() async {
    final token = await readAccessToken();
    final rawMetadata = await _storage.read(key: authSessionKey);
    if (token == null && rawMetadata == null) {
      return (status: StoredSessionStatus.absent, session: null);
    }
    if (token == null || token.trim().isEmpty || rawMetadata == null) {
      return (status: StoredSessionStatus.invalid, session: null);
    }

    try {
      final json = jsonDecode(rawMetadata);
      if (json is! Map) {
        return (status: StoredSessionStatus.invalid, session: null);
      }
      final metadata = PersistedSessionMetadata.fromJson(
        Map<String, Object?>.from(json),
      );
      if (metadata.schemaVersion != 1 ||
          metadata.userId.trim().isEmpty ||
          metadata.identifierType.name == 'unknown') {
        return (status: StoredSessionStatus.invalid, session: null);
      }
      if (!metadata.expiresAt.isAfter(DateTime.now().toUtc())) {
        return (status: StoredSessionStatus.expired, session: null);
      }
      final session = AuthSession(
        accessToken: token,
        expiresAt: metadata.expiresAt,
        userId: metadata.userId,
        email: metadata.email,
        phoneNumber: metadata.phoneNumber,
        identifierType: metadata.identifierType,
      );
      return (status: StoredSessionStatus.valid, session: session);
    } catch (_) {
      return (status: StoredSessionStatus.invalid, session: null);
    }
  }

  Future<AuthSession?> readSession() async =>
      (await readSessionResult()).session;

  Future<String?> readAccessToken() => _storage.read(key: accessTokenKey);

  Future<void> clearAuthSession() async {
    await _storage.delete(key: accessTokenKey);
    await _storage.delete(key: authSessionKey);
  }

  Future<String?> readDeviceToken() => _storage.read(key: deviceTokenKey);

  Future<void> writeDeviceToken(String token) =>
      _storage.write(key: deviceTokenKey, value: token);

  // Device-bound records (biometric enrollment, remembered login) never sync
  // to iCloud or migrate to another device.
  static const _deviceOnlyAppleOptions = IOSOptions(
    accessibility: KeychainAccessibility.unlocked_this_device,
  );

  String biometricKey(BiometricStorageKey key) =>
      '$_prefix.biometric.v1.${key.name}';

  Future<String?> readBiometricValue(BiometricStorageKey key) =>
      _storage.read(key: biometricKey(key), iOptions: _deviceOnlyAppleOptions);

  Future<bool> hasBiometricValue(BiometricStorageKey key) => _storage
      .containsKey(key: biometricKey(key), iOptions: _deviceOnlyAppleOptions);

  Future<void> writeBiometricValue(BiometricStorageKey key, String value) =>
      _storage.write(
        key: biometricKey(key),
        value: value,
        iOptions: _deviceOnlyAppleOptions,
      );

  Future<void> deleteBiometricValue(BiometricStorageKey key) => _storage.delete(
    key: biometricKey(key),
    iOptions: _deviceOnlyAppleOptions,
  );

  String biometricTransferKey(BiometricTransferStorageKey key) =>
      '$_prefix.biometric_transfer.v1.${key.name}';

  Future<String?> readBiometricTransferValue(BiometricTransferStorageKey key) =>
      _storage.read(
        key: biometricTransferKey(key),
        iOptions: _deviceOnlyAppleOptions,
      );

  Future<bool> hasBiometricTransferValue(BiometricTransferStorageKey key) =>
      _storage.containsKey(
        key: biometricTransferKey(key),
        iOptions: _deviceOnlyAppleOptions,
      );

  Future<void> writeBiometricTransferValue(
    BiometricTransferStorageKey key,
    String value,
  ) => _storage.write(
    key: biometricTransferKey(key),
    value: value,
    iOptions: _deviceOnlyAppleOptions,
  );

  Future<void> deleteBiometricTransferValue(BiometricTransferStorageKey key) =>
      _storage.delete(
        key: biometricTransferKey(key),
        iOptions: _deviceOnlyAppleOptions,
      );

  // Shares the device-only accessibility so it never travels further than the
  // records it relates to.
  String get lastOpenKey => '$_prefix.app_open.v1.last_open';

  Future<String?> readLastOpen() =>
      _storage.read(key: lastOpenKey, iOptions: _deviceOnlyAppleOptions);

  Future<void> writeLastOpen(String value) => _storage.write(
    key: lastOpenKey,
    value: value,
    iOptions: _deviceOnlyAppleOptions,
  );

  String get rememberedLoginKey => '$_prefix.remembered_login.v1.profile';

  Future<String?> readRememberedLogin() =>
      _storage.read(key: rememberedLoginKey, iOptions: _deviceOnlyAppleOptions);

  Future<void> writeRememberedLogin(String value) => _storage.write(
    key: rememberedLoginKey,
    value: value,
    iOptions: _deviceOnlyAppleOptions,
  );

  Future<void> deleteRememberedLogin() => _storage.delete(
    key: rememberedLoginKey,
    iOptions: _deviceOnlyAppleOptions,
  );

  /// Set once the one-time copy from a biometric enrollment has been settled.
  /// Deliberately survives a forget so a cleared account is not resurrected.
  String get rememberedLoginMigratedKey =>
      '$_prefix.remembered_login.v1.migrated';

  Future<String?> readRememberedLoginMigrated() => _storage.read(
    key: rememberedLoginMigratedKey,
    iOptions: _deviceOnlyAppleOptions,
  );

  Future<void> writeRememberedLoginMigrated() => _storage.write(
    key: rememberedLoginMigratedKey,
    value: '1',
    iOptions: _deviceOnlyAppleOptions,
  );

  String _savingsRemindersKey(String userId) =>
      '$_prefix.savings_reminders.$userId';

  /// The signed-in user's savings reminder record; missing or corrupt reads
  /// as empty.
  Future<SavingsReminderRecord> readSavingsReminders(String userId) async {
    try {
      final raw = await _storage.read(key: _savingsRemindersKey(userId));
      if (raw == null) return SavingsReminderRecord.empty;
      return SavingsReminderRecord.fromJson(jsonDecode(raw));
    } catch (_) {
      return SavingsReminderRecord.empty;
    }
  }

  Future<void> writeSavingsReminders(
    String userId,
    SavingsReminderRecord record,
  ) => _storage.write(
    key: _savingsRemindersKey(userId),
    value: jsonEncode(record.toJson()),
  );

  Future<void> deleteSavingsReminders(String userId) =>
      _storage.delete(key: _savingsRemindersKey(userId));
}
