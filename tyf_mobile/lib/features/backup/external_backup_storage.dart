import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backup_validation.dart';

const kExternalBackupDirUri = 'external_backup_dir_uri';
const kExternalBackupDirName = 'external_backup_dir_name';
const kLastExternalBackupAt = 'last_external_backup_at';
const kLastExternalBackupSize = 'last_external_backup_size';
const kLastExternalBackupError = 'last_external_backup_error';

/// Represents a persisted external backup folder (Android SAF tree URI).
@immutable
class ExternalBackupFolder {
  const ExternalBackupFolder({
    required this.uri,
    required this.displayName,
    required this.hasAccess,
  });

  final String uri;
  final String displayName;
  final bool hasAccess;
}

/// Lightweight metadata for a `.tyfbackup` file stored in an external folder.
@immutable
class ExternalBackupEntry {
  const ExternalBackupEntry({
    required this.uri,
    required this.name,
    required this.sizeBytes,
    required this.modifiedAt,
  });

  final String uri;
  final String name;
  final int sizeBytes;
  final DateTime modifiedAt;
}

/// Abstracts persistent external backup directory operations so Android SAF
/// and unit tests share one clean interface.
abstract class ExternalBackupDriver {
  bool get isSupported;
  Future<({String uri, String displayName})?> pickDirectory();
  Future<bool> hasDirectoryAccess(String uri);
  Future<List<ExternalBackupEntry>> listDirectoryBackups(String treeUri);
  Future<String> saveToDirectory(String treeUri, String name, Uint8List bytes);
  Future<Uint8List> readDocumentUri(String uri, int maxBytes);
  Future<bool> deleteDocumentUri(String uri);
}

class MethodChannelExternalBackupDriver implements ExternalBackupDriver {
  const MethodChannelExternalBackupDriver();

  static const _channel = MethodChannel('tyf/backup_documents');

  @override
  bool get isSupported => !kIsWeb && Platform.isAndroid;

  @override
  Future<({String uri, String displayName})?> pickDirectory() async {
    if (!isSupported) return null;
    final raw = await _channel.invokeMapMethod<String, dynamic>(
      'pickDirectory',
    );
    if (raw == null) return null;
    final uri = raw['uri'] as String?;
    final displayName = raw['displayName'] as String?;
    if (uri == null || uri.isEmpty) return null;
    return (
      uri: uri,
      displayName: (displayName == null || displayName.isEmpty)
          ? 'Selected folder'
          : displayName,
    );
  }

  @override
  Future<bool> hasDirectoryAccess(String uri) async {
    if (!isSupported || uri.isEmpty) return false;
    try {
      return await _channel.invokeMethod<bool>('hasDirectoryAccess', {
            'uri': uri,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<ExternalBackupEntry>> listDirectoryBackups(String treeUri) async {
    if (!isSupported || treeUri.isEmpty) return const [];
    final raw = await _channel.invokeListMethod<dynamic>(
      'listDirectoryBackups',
      {'uri': treeUri},
    );
    if (raw == null) return const [];
    final entries = <ExternalBackupEntry>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final uri = item['uri'] as String?;
      final name = item['name'] as String?;
      if (uri == null || name == null) continue;
      final sizeBytes = (item['sizeBytes'] as num?)?.toInt() ?? 0;
      final modMs = (item['lastModifiedMs'] as num?)?.toInt() ?? 0;
      entries.add(
        ExternalBackupEntry(
          uri: uri,
          name: name,
          sizeBytes: sizeBytes,
          modifiedAt: modMs > 0
              ? DateTime.fromMillisecondsSinceEpoch(modMs)
              : DateTime.fromMillisecondsSinceEpoch(0),
        ),
      );
    }
    entries.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    return entries;
  }

  @override
  Future<String> saveToDirectory(
    String treeUri,
    String name,
    Uint8List bytes,
  ) async {
    final createdUri = await _channel.invokeMethod<String>('saveToDirectory', {
      'treeUri': treeUri,
      'name': name,
      'bytes': bytes,
    });
    if (createdUri == null || createdUri.isEmpty) {
      throw const FileSystemException('Could not save external backup.');
    }
    return createdUri;
  }

  @override
  Future<Uint8List> readDocumentUri(String uri, int maxBytes) async {
    final bytes = await _channel.invokeMethod<Uint8List>('readDocumentUri', {
      'uri': uri,
      'maxBytes': maxBytes,
    });
    if (bytes == null) {
      throw const FileSystemException('Could not read external backup.');
    }
    return bytes;
  }

  @override
  Future<bool> deleteDocumentUri(String uri) async {
    return await _channel.invokeMethod<bool>('deleteDocumentUri', {
          'uri': uri,
        }) ??
        false;
  }
}

/// Manages the optional user-selected external backup folder (e.g.
/// `Documents/TYF/Backups/` on Android via SAF) and tracks external save status.
class ExternalBackupStorage {
  ExternalBackupStorage(
    this.preferences, {
    ExternalBackupDriver? driver,
  }) : driver = driver ?? const MethodChannelExternalBackupDriver();

  final SharedPreferences preferences;
  final ExternalBackupDriver driver;

  bool get isSupported => driver.isSupported;

  String? get configuredUri => preferences.getString(kExternalBackupDirUri);

  String? get configuredDisplayName =>
      preferences.getString(kExternalBackupDirName);

  DateTime? get lastBackupAt =>
      DateTime.tryParse(preferences.getString(kLastExternalBackupAt) ?? '');

  int? get lastBackupSizeBytes => preferences.getInt(kLastExternalBackupSize);

  String? get lastError => preferences.getString(kLastExternalBackupError);

  Future<ExternalBackupFolder?> currentFolder() async {
    final uri = configuredUri;
    if (uri == null || uri.isEmpty) return null;
    final hasAccess = await driver.hasDirectoryAccess(uri);
    return ExternalBackupFolder(
      uri: uri,
      displayName: configuredDisplayName ?? 'External backup folder',
      hasAccess: hasAccess,
    );
  }

  Future<ExternalBackupFolder?> pickAndSaveFolder() async {
    final picked = await driver.pickDirectory();
    if (picked == null) return null;
    await preferences.setString(kExternalBackupDirUri, picked.uri);
    await preferences.setString(kExternalBackupDirName, picked.displayName);
    await preferences.remove(kLastExternalBackupError);
    return ExternalBackupFolder(
      uri: picked.uri,
      displayName: picked.displayName,
      hasAccess: true,
    );
  }

  Future<void> clearFolder() async {
    await preferences.remove(kExternalBackupDirUri);
    await preferences.remove(kExternalBackupDirName);
    await preferences.remove(kLastExternalBackupError);
  }

  /// Writes and verifies an encrypted backup into the configured external folder
  /// and prunes only older managed `TYF-Auto-*` files (preserving manual exports).
  Future<bool> saveManagedAutoBackup({
    required String name,
    required Uint8List bytes,
    required int retention,
  }) async {
    final folder = await currentFolder();
    if (folder == null) return false;
    if (!folder.hasAccess) {
      await preferences.setString(
        kLastExternalBackupError,
        'External folder permission was revoked or is unavailable.',
      );
      return false;
    }
    try {
      await driver.saveToDirectory(folder.uri, name, bytes);
      await preferences.setString(
        kLastExternalBackupAt,
        DateTime.now().toUtc().toIso8601String(),
      );
      await preferences.setInt(kLastExternalBackupSize, bytes.length);
      await preferences.remove(kLastExternalBackupError);
      await _pruneManagedAutoBackups(
        folder.uri,
        keep: retention,
        protectedName: name,
      );
      return true;
    } on PlatformException catch (e) {
      await preferences.setString(
        kLastExternalBackupError,
        e.message ?? 'Could not save to external backup folder.',
      );
      return false;
    } catch (e) {
      await preferences.setString(
        kLastExternalBackupError,
        e.toString(),
      );
      return false;
    }
  }

  Future<void> _pruneManagedAutoBackups(
    String treeUri, {
    required int keep,
    required String protectedName,
  }) async {
    if (keep < 1) return;
    final entries = await driver.listDirectoryBackups(treeUri);
    final managed = entries
        .where((e) => e.name.startsWith('TYF-Auto-') && e.name.endsWith('.tyfbackup'))
        .toList()
      ..sort((a, b) => b.name.compareTo(a.name));
    if (managed.length <= keep) return;
    var remaining = managed.length;
    for (var i = keep; i < managed.length; i++) {
      if (remaining <= 1) break;
      final item = managed[i];
      if (item.name == protectedName) continue;
      try {
        await driver.deleteDocumentUri(item.uri);
        remaining--;
      } catch (_) {}
    }
  }

  Future<List<ExternalBackupEntry>> listBackupsInFolder(String treeUri) =>
      driver.listDirectoryBackups(treeUri);

  Future<Uint8List> readBackupUri(String uri) =>
      driver.readDocumentUri(uri, maxBackupBytes);

  Future<bool> deleteBackupUri(String uri) => driver.deleteDocumentUri(uri);
}
