import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'backup_validation.dart';

const _magic = 'TYFBackup/$backupFormatVersion';
final _aad = utf8.encode(_magic);

Future<SecretKey> _derive(String password, List<int> salt) => Argon2id(
  parallelism: 1,
  memory: 32768,
  iterations: 3,
  hashLength: 32,
).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);

/// Handles the password-authenticated envelope independently of its contents.
Future<Uint8List> encryptBackup(List<int> json, String password) async {
  if (json.length > maxBackupBytes * 3 ~/ 4 - 1024) {
    throw const FormatException('The backup exceeds the supported file size.');
  }
  final random = Random.secure();
  final salt = List.generate(16, (_) => random.nextInt(256));
  final box = await AesGcm.with256bits().encrypt(
    json,
    secretKey: await _derive(password, salt),
    aad: _aad,
  );
  return Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'format': _magic,
        'salt': base64Encode(salt),
        'nonce': base64Encode(box.nonce),
        'tag': base64Encode(box.mac.bytes),
        'ciphertext': base64Encode(box.cipherText),
      }),
    ),
  );
}

Future<List<int>> decryptBackup(Uint8List bytes, String password) async {
  if (bytes.isEmpty || bytes.length > maxBackupBytes) {
    throw const FormatException(
      'The backup is empty or exceeds the size limit.',
    );
  }

  final envelope = jsonDecode(utf8.decode(bytes));
  if (envelope is! Map<String, Object?> || envelope['format'] != _magic) {
    throw const FormatException('This is not a supported TYF backup.');
  }

  Uint8List field(String name, [int? length]) {
    final value = envelope[name];
    if (value is! String) {
      throw const FormatException('Invalid backup envelope.');
    }
    final decoded = base64Decode(value);
    if (length != null && decoded.length != length) {
      throw const FormatException('Invalid backup envelope.');
    }
    return decoded;
  }

  final salt = field('salt', 16);
  final box = SecretBox(
    field('ciphertext'),
    nonce: field('nonce', 12),
    mac: Mac(field('tag', 16)),
  );
  try {
    return await AesGcm.with256bits().decrypt(
      box,
      secretKey: await _derive(password, salt),
      aad: _aad,
    );
  } on SecretBoxAuthenticationError {
    throw const FormatException(
      'The password is incorrect or the file is damaged.',
    );
  }
}
