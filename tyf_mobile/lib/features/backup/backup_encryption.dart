import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'backup_validation.dart';

const _magicV1 = 'TYFBackup/1';
const _magicV2 = 'TYFBackup/2';
const _magicV3 = 'TYFBackup/3';
final _aadV1 = utf8.encode(_magicV1);
final _aadV2 = utf8.encode(_magicV2);
final _aadWrap = utf8.encode('TYFBackup/2/key');

/// Lightweight format inspection without decrypting or loading full snapshot.
({int formatVersion, bool requiresPassword}) inspectBackupFormat(
  Uint8List bytes,
) {
  if (bytes.isEmpty || bytes.length > maxBackupBytes) {
    throw const FormatException(
      'The backup is empty or exceeds the size limit.',
    );
  }
  final envelope = jsonDecode(utf8.decode(bytes));
  if (envelope is! Map<String, Object?>) {
    throw const FormatException('This is not a supported TYF backup.');
  }
  return switch (envelope['format']) {
    _magicV3 => (formatVersion: 3, requiresPassword: false),
    _magicV2 => (formatVersion: 2, requiresPassword: true),
    _magicV1 => (formatVersion: 1, requiresPassword: true),
    _ => throw const FormatException('This is not a supported TYF backup.'),
  };
}

/// Encodes an unencrypted, SHA-256 integrity-verified `TYFBackup/3` envelope.
Future<Uint8List> encodeUnencryptedBackup(List<int> json) async {
  if (json.length > maxBackupBytes * 3 ~/ 4 - 1024) {
    throw const FormatException('The backup exceeds the supported file size.');
  }
  final digest = await Sha256().hash(json);
  return Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'format': _magicV3,
        'encoding': 'utf8-base64',
        'sha256': base64Encode(digest.bytes),
        'payload': base64Encode(json),
      }),
    ),
  );
}

Future<SecretKey> _derive(String password, List<int> salt) => Argon2id(
  parallelism: 1,
  memory: 32768,
  iterations: 3,
  hashLength: 32,
).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);

/// Wraps a 32-byte key using Argon2id([password], random 16B salt) + AES-256-GCM.
Future<Map<String, Object?>> wrapKeyWithPassphrase(
  Uint8List keyBytes,
  String password,
) async {
  final random = Random.secure();
  final salt = List.generate(16, (_) => random.nextInt(256));
  final box = await AesGcm.with256bits().encrypt(
    keyBytes,
    secretKey: await _derive(password, salt),
    aad: _aadWrap,
  );
  return {
    'salt': base64Encode(salt),
    'nonce': base64Encode(box.nonce),
    'tag': base64Encode(box.mac.bytes),
    'wrappedKey': base64Encode(box.cipherText),
  };
}

/// Unwraps a 32-byte key previously wrapped by [wrapKeyWithPassphrase].
Future<Uint8List> unwrapKeyWithPassphrase(
  Map<String, Object?> wrap,
  String password,
) async {
  final salt = _decodeField(wrap, 'salt', 16);
  final box = SecretBox(
    _decodeField(wrap, 'wrappedKey'),
    nonce: _decodeField(wrap, 'nonce', 12),
    mac: Mac(_decodeField(wrap, 'tag', 16)),
  );
  try {
    final clear = await AesGcm.with256bits().decrypt(
      box,
      secretKey: await _derive(password, salt),
      aad: _aadWrap,
    );
    return Uint8List.fromList(clear);
  } on SecretBoxAuthenticationError {
    throw const FormatException(
      'The password is incorrect or the file is damaged.',
    );
  }
}

/// Encrypts a portable v1 backup using [password] directly (Argon2id + AES-256-GCM).
Future<Uint8List> encryptBackup(List<int> json, String password) async {
  if (json.length > maxBackupBytes * 3 ~/ 4 - 1024) {
    throw const FormatException('The backup exceeds the supported file size.');
  }
  final random = Random.secure();
  final salt = List.generate(16, (_) => random.nextInt(256));
  final box = await AesGcm.with256bits().encrypt(
    json,
    secretKey: await _derive(password, salt),
    aad: _aadV1,
  );
  return Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'format': _magicV1,
        'salt': base64Encode(salt),
        'nonce': base64Encode(box.nonce),
        'tag': base64Encode(box.mac.bytes),
        'ciphertext': base64Encode(box.cipherText),
      }),
    ),
  );
}

/// Encrypts a v2 backup using a fresh per-backup 256-bit DEK wrapped by
/// [masterKey], alongside [recoveryWrap] so another device can recover the DEK
/// using only the recovery passphrase.
Future<Uint8List> encryptBackupV2(
  List<int> json, {
  required Uint8List masterKey,
  required Map<String, Object?> recoveryWrap,
}) async {
  if (json.length > maxBackupBytes * 3 ~/ 4 - 2048) {
    throw const FormatException('The backup exceeds the supported file size.');
  }
  final random = Random.secure();
  final dek = Uint8List.fromList(
    List.generate(32, (_) => random.nextInt(256)),
  );
  final aes = AesGcm.with256bits();
  final payloadBox = await aes.encrypt(
    json,
    secretKey: SecretKey(dek),
    aad: _aadV2,
  );
  final dekBox = await aes.encrypt(
    dek,
    secretKey: SecretKey(masterKey),
    aad: _aadWrap,
  );
  return Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'format': _magicV2,
        'recoveryWrap': recoveryWrap,
        'dekWrap': {
          'nonce': base64Encode(dekBox.nonce),
          'tag': base64Encode(dekBox.mac.bytes),
          'wrappedKey': base64Encode(dekBox.cipherText),
        },
        'nonce': base64Encode(payloadBox.nonce),
        'tag': base64Encode(payloadBox.mac.bytes),
        'ciphertext': base64Encode(payloadBox.cipherText),
      }),
    ),
  );
}

/// Decrypts either `TYFBackup/1` (using [password]) or `TYFBackup/2` (using
/// [masterKey] for unattended local recovery or [password] for cross-device recovery).
Future<List<int>> decryptBackup(
  Uint8List bytes,
  String password, {
  Uint8List? masterKey,
}) async {
  if (bytes.isEmpty || bytes.length > maxBackupBytes) {
    throw const FormatException(
      'The backup is empty or exceeds the size limit.',
    );
  }

  final envelope = jsonDecode(utf8.decode(bytes));
  if (envelope is! Map<String, Object?>) {
    throw const FormatException('This is not a supported TYF backup.');
  }

  final format = envelope['format'];
  if (format == _magicV3) {
    final payloadBytes = _decodeField(envelope, 'payload');
    final expectedHash = _decodeField(envelope, 'sha256', 32);
    final actualDigest = await Sha256().hash(payloadBytes);
    var matches = actualDigest.bytes.length == expectedHash.length;
    if (matches) {
      for (var i = 0; i < expectedHash.length; i++) {
        if (actualDigest.bytes[i] != expectedHash[i]) {
          matches = false;
          break;
        }
      }
    }
    if (!matches) {
      throw const FormatException(
        'The backup file is damaged or failed integrity verification.',
      );
    }
    return payloadBytes;
  }

  if (format == _magicV1) {
    final salt = _decodeField(envelope, 'salt', 16);
    final box = SecretBox(
      _decodeField(envelope, 'ciphertext'),
      nonce: _decodeField(envelope, 'nonce', 12),
      mac: Mac(_decodeField(envelope, 'tag', 16)),
    );
    try {
      return await AesGcm.with256bits().decrypt(
        box,
        secretKey: await _derive(password, salt),
        aad: _aadV1,
      );
    } on SecretBoxAuthenticationError {
      throw const FormatException(
        'The password is incorrect or the file is damaged.',
      );
    }
  }

  if (format == _magicV2) {
    final recoveryWrap = envelope['recoveryWrap'];
    final dekWrap = envelope['dekWrap'];
    if (recoveryWrap is! Map<String, Object?> ||
        dekWrap is! Map<String, Object?>) {
      throw const FormatException('Invalid backup envelope.');
    }
    final mk =
        masterKey ?? await unwrapKeyWithPassphrase(recoveryWrap, password);
    final dekBox = SecretBox(
      _decodeField(dekWrap, 'wrappedKey'),
      nonce: _decodeField(dekWrap, 'nonce', 12),
      mac: Mac(_decodeField(dekWrap, 'tag', 16)),
    );
    final aes = AesGcm.with256bits();
    final List<int> dek;
    try {
      dek = await aes.decrypt(
        dekBox,
        secretKey: SecretKey(mk),
        aad: _aadWrap,
      );
    } on SecretBoxAuthenticationError {
      throw const FormatException(
        'The password is incorrect or the file is damaged.',
      );
    }
    final payloadBox = SecretBox(
      _decodeField(envelope, 'ciphertext'),
      nonce: _decodeField(envelope, 'nonce', 12),
      mac: Mac(_decodeField(envelope, 'tag', 16)),
    );
    try {
      return await aes.decrypt(
        payloadBox,
        secretKey: SecretKey(dek),
        aad: _aadV2,
      );
    } on SecretBoxAuthenticationError {
      throw const FormatException(
        'The password is incorrect or the file is damaged.',
      );
    }
  }

  throw const FormatException('This is not a supported TYF backup.');
}

Uint8List _decodeField(
  Map<String, Object?> map,
  String name, [
  int? length,
]) {
  final value = map[name];
  if (value is! String) {
    throw const FormatException('Invalid backup envelope.');
  }
  final decoded = base64Decode(value);
  if (length != null && decoded.length != length) {
    throw const FormatException('Invalid backup envelope.');
  }
  return decoded;
}
