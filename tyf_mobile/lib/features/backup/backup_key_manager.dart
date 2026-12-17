import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'backup_encryption.dart';

/// The device key and its passphrase-wrapped copy used to encrypt backups.
typedef BackupKeys = ({Uint8List masterKey, Map<String, Object?> recoveryWrap});

/// Shown when a backup is attempted before a recovery passphrase exists.
const backupPassphraseNeededMessage =
    'Set a recovery passphrase in Backup & Restore to turn on encrypted '
    'backups.';

/// Platform-agnostic secure key storage (Keychain/Keystore in production,
/// in-memory in unit tests).
abstract class SecureKeyStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureKeyStore implements SecureKeyStore {
  FlutterSecureKeyStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class InMemorySecureKeyStore implements SecureKeyStore {
  final _data = <String, String>{};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> delete(String key) async => _data.remove(key);
}

/// Manages the device-bound Backup Master Key (in Keychain/Keystore) and its
/// Argon2id-wrapped portable recovery copy for TYFBackup/2 unattended backups.
class BackupKeyManager {
  const BackupKeyManager(this._store);

  final SecureKeyStore _store;

  static const _kMasterKey = 'tyf_backup_master_key_v2';
  static const _kRecoveryWrap = 'tyf_backup_recovery_wrap_v2';

  Future<bool> isConfigured() async {
    final mk = await _store.read(_kMasterKey);
    final wrap = await _store.read(_kRecoveryWrap);
    return mk != null && mk.isNotEmpty && wrap != null && wrap.isNotEmpty;
  }

  /// Generates a fresh 256-bit Master Key, wraps it with [passphrase] via
  /// Argon2id + AES-256-GCM, and stores both in secure storage.
  Future<void> setupRecoveryPassphrase(String passphrase) async {
    final random = Random.secure();
    final masterKey = Uint8List.fromList(
      List.generate(32, (_) => random.nextInt(256)),
    );
    final wrap = await wrapKeyWithPassphrase(masterKey, passphrase);
    await _store.write(_kMasterKey, base64Encode(masterKey));
    await _store.write(_kRecoveryWrap, jsonEncode(wrap));
  }

  /// Verifies [currentPassphrase] and re-wraps the existing Master Key with
  /// [newPassphrase]. Existing backups keep their embedded recovery wrap and
  /// remain decryptable with the passphrase active when they were created.
  Future<void> changeRecoveryPassphrase({
    required String currentPassphrase,
    required String newPassphrase,
  }) async {
    final wrapRaw = await _store.read(_kRecoveryWrap);
    if (wrapRaw == null) {
      throw StateError('Recovery passphrase is not configured.');
    }
    final wrap = Map<String, Object?>.from(jsonDecode(wrapRaw) as Map);
    final masterKey = await unwrapKeyWithPassphrase(wrap, currentPassphrase);
    final newWrap = await wrapKeyWithPassphrase(masterKey, newPassphrase);
    await _store.write(_kRecoveryWrap, jsonEncode(newWrap));
  }

  Future<({Uint8List masterKey, Map<String, Object?> recoveryWrap})>
  loadMaterial() async {
    final mkRaw = await _store.read(_kMasterKey);
    final wrapRaw = await _store.read(_kRecoveryWrap);
    if (mkRaw == null || wrapRaw == null) {
      throw StateError('Automatic backup recovery key is not configured.');
    }
    return (
      masterKey: base64Decode(mkRaw),
      recoveryWrap: Map<String, Object?>.from(jsonDecode(wrapRaw) as Map),
    );
  }

  Future<Uint8List?> readMasterKeyOrNull() async {
    try {
      final raw = await _store.read(_kMasterKey);
      if (raw == null || raw.isEmpty) return null;
      return base64Decode(raw);
    } catch (_) {
      // Secure storage can become unreadable (e.g. after an OS restore).
      return null;
    }
  }

  /// The keys for encrypting a new backup, or null if no recovery passphrase
  /// has been set on this phone yet.
  Future<BackupKeys?> loadMaterialOrNull() async {
    try {
      if (!await isConfigured()) return null;
      return await loadMaterial();
    } catch (_) {
      return null;
    }
  }

  /// Like [loadMaterialOrNull], but throws a readable error for unattended
  /// backups that can't ask the user.
  Future<BackupKeys> requireMaterial() async {
    final keys = await loadMaterialOrNull();
    if (keys == null) throw StateError(backupPassphraseNeededMessage);
    return keys;
  }

  /// After restoring an encrypted backup on a phone with no key yet (a new
  /// phone), adopts that backup's key so later backups stay readable with
  /// the same recovery passphrase. Does nothing if a key already exists.
  Future<void> adoptFromBackup(
    Map<String, Object?> recoveryWrap,
    String passphrase,
  ) async {
    if (await isConfigured()) return;
    final masterKey = await unwrapKeyWithPassphrase(recoveryWrap, passphrase);
    await _store.write(_kMasterKey, base64Encode(masterKey));
    await _store.write(_kRecoveryWrap, jsonEncode(recoveryWrap));
  }

  Future<void> clear() async {
    await _store.delete(_kMasterKey);
    await _store.delete(_kRecoveryWrap);
  }
}
