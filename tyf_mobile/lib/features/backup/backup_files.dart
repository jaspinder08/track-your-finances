import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'backup_validation.dart';

class BackupFiles {
  const BackupFiles();

  static const _documents = MethodChannel('tyf/backup_documents');
  static const defaultSafetyRetention = 3;

  Future<bool> save(String name, Uint8List bytes) async {
    if (Platform.isAndroid || Platform.isIOS) {
      return await _documents.invokeMethod<bool>('save', {
            'name': name,
            'bytes': bytes,
          }) ??
          false;
    }
    final destination = await FilePicker.platform.saveFile(
      dialogTitle: 'Save TYF backup',
      fileName: name,
      bytes: bytes,
    );
    if (destination == null) return false;
    final file = File(destination);
    final staging = await file.parent.createTemp('.tyf-backup-');
    try {
      final partial = File(p.join(staging.path, name));
      await partial.writeAsBytes(bytes, flush: true);
      await _verify(partial, bytes);
      await partial.rename(file.path);
      await _verify(file, bytes);
      return true;
    } finally {
      await staging.delete(recursive: true);
    }
  }

  Future<Uint8List?> pick() async {
    if (Platform.isAndroid || Platform.isIOS) {
      return _documents.invokeMethod<Uint8List>('open', maxBackupBytes);
    }
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Choose a TYF backup',
      withData: false,
    );
    final path = result?.files.single.path;
    return path == null ? null : _read(File(path));
  }

  Future<bool> share(String name, Uint8List bytes, Rect? origin) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'application/octet-stream')],
        fileNameOverrides: [name],
        sharePositionOrigin: origin,
      ),
    );
    return result.status == ShareResultStatus.success;
  }

  Future<Directory> _safetyDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory(
      p.join(support.path, 'restore_safety'),
    ).create(recursive: true);
  }

  Future<File?> latestSafetyFile() async {
    final directory = await _safetyDirectory();
    final backups = await directory
        .list()
        .where((entry) => entry is File && entry.path.endsWith('.tyfbackup'))
        .cast<File>()
        .toList();
    backups.sort((a, b) => b.path.compareTo(a.path));
    return backups.firstOrNull;
  }

  Future<void> writeSafety(String name, Uint8List bytes) async {
    final directory = await _safetyDirectory();
    final partial = File(p.join(directory.path, '$name.partial'));
    try {
      await partial.writeAsBytes(bytes, flush: true);
      await _verify(partial, bytes);
      await partial.rename(p.join(directory.path, name));
    } finally {
      if (await partial.exists()) await partial.delete();
    }
  }

  /// Keeps the latest [keep] TYF-managed safety backups in `restore_safety`
  /// and removes abandoned `.partial` files older than [stalePartialAge].
  /// Never deletes [protectedName] or the last remaining valid safety backup.
  Future<void> pruneSafetyBackups({
    int keep = defaultSafetyRetention,
    String? protectedName,
    Duration stalePartialAge = const Duration(hours: 1),
  }) async {
    if (keep < 1) return;
    final directory = await _safetyDirectory();
    final entries = await directory.list().toList();
    final now = DateTime.now();

    // Clean up abandoned `.partial` files left behind by crashed writes.
    for (final entry in entries) {
      if (entry is! File || !entry.path.endsWith('.tyfbackup.partial')) {
        continue;
      }
      if (protectedName != null &&
          p.basename(entry.path) == '$protectedName.partial') {
        continue;
      }
      try {
        final modified = await entry.lastModified();
        if (now.difference(modified) >= stalePartialAge) {
          await entry.delete();
        }
      } catch (_) {}
    }

    final backups =
        entries
            .whereType<File>()
            .where(
              (f) =>
                  p.basename(f.path).startsWith('TYF-') &&
                  f.path.endsWith('.tyfbackup'),
            )
            .toList()
          ..sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));

    if (backups.length <= keep) return;
    var remaining = backups.length;
    for (var i = keep; i < backups.length; i++) {
      if (remaining <= 1) break;
      final file = backups[i];
      if (protectedName != null && p.basename(file.path) == protectedName) {
        continue;
      }
      try {
        await file.delete();
        remaining--;
      } catch (_) {}
    }
  }

  Future<bool> shareSafety(Rect? origin) async {
    final file = await latestSafetyFile();
    if (file == null) throw StateError('No pre-restore backup is available.');
    return share(p.basename(file.path), await _read(file), origin);
  }

  Future<Uint8List> _read(File file) async {
    if (await file.length() > maxBackupBytes) {
      throw const FormatException(
        'The backup exceeds the supported file size.',
      );
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in file.openRead(0, maxBackupBytes + 1)) {
      bytes.add(chunk);
    }
    if (bytes.length > maxBackupBytes) {
      throw const FormatException(
        'The backup exceeds the supported file size.',
      );
    }
    return bytes.takeBytes();
  }

  Future<void> _verify(File file, Uint8List expected) async {
    if (!listEquals(await _read(file), expected)) {
      throw const FileSystemException(
        'The saved backup could not be verified.',
      );
    }
  }
}
