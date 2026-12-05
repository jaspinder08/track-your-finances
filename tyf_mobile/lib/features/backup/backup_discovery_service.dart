import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'auto_backup_service.dart';
import 'backup_preferences.dart';
import 'backup_validation.dart';
import 'external_backup_storage.dart';

enum BackupDiscoveryStatus {
  backupFound,
  noBackupFound,
  permissionRequired,
  unsupportedBackup,
  discoveryFailed,
}

enum BackupSourceKind { internalAuto, externalFolder }

/// Unverified metadata for a discovered `.tyfbackup` file.
/// A file must never be treated as verified or recoverable until
/// authentication and decryption succeed.
@immutable
class DiscoveredBackupCandidate {
  const DiscoveredBackupCandidate({
    required this.source,
    required this.locationLabel,
    required this.name,
    required this.pathOrUri,
    required this.sizeBytes,
    required this.modifiedAt,
    this.formatVersion,
    this.encryptionLabel = 'TYF backup file (unverified)',
    this.isSupportedFormat = true,
    this.file,
  });

  final BackupSourceKind source;
  final String locationLabel;
  final String name;
  final String pathOrUri;
  final int sizeBytes;
  final DateTime modifiedAt;
  final int? formatVersion;
  final String encryptionLabel;
  final bool isSupportedFormat;
  final File? file;
}

@immutable
class BackupDiscoveryResult {
  const BackupDiscoveryResult({
    required this.status,
    this.candidates = const [],
    this.hasPendingRecovery = false,
    this.hasExistingLiveData = false,
    this.existingLiveEntryCount = 0,
    this.permissionMissing = false,
    this.errorMessage,
  });

  final BackupDiscoveryStatus status;
  final List<DiscoveredBackupCandidate> candidates;
  final bool hasPendingRecovery;
  final bool hasExistingLiveData;
  final int existingLiveEntryCount;
  final bool permissionMissing;
  final String? errorMessage;

  DiscoveredBackupCandidate? get latestCandidate =>
      candidates.where((c) => c.isSupportedFormat).firstOrNull;
}

/// Lightweight, offline-only local backup discovery service.
/// Does not require Google Sign-In or internet, does not scan the entire
/// device, and does not request unrestricted storage permissions.
class BackupDiscoveryService {
  const BackupDiscoveryService({
    required this.preferences,
    required this.autoBackup,
    required this.externalStorage,
  });

  final SharedPreferences preferences;
  final AutoBackupService autoBackup;
  final ExternalBackupStorage externalStorage;

  Future<BackupDiscoveryResult> discover({
    Duration timeout = const Duration(seconds: 6),
  }) async {
    try {
      return await _discoverInternal().timeout(
        timeout,
        onTimeout: () => const BackupDiscoveryResult(
          status: BackupDiscoveryStatus.discoveryFailed,
          errorMessage: 'Backup discovery timed out.',
        ),
      );
    } catch (e) {
      return BackupDiscoveryResult(
        status: BackupDiscoveryStatus.discoveryFailed,
        errorMessage: e.toString(),
      );
    }
  }

  Future<BackupDiscoveryResult> _discoverInternal() async {
    try {
      final pendingRecovery =
          preferences.getString(restorePendingKey) != null;

      var existingLiveEntryCount = 0;
      var hasExistingLiveData = false;
      try {
        final db = await autoBackup.repository.database.database;
        existingLiveEntryCount =
            Sqflite.firstIntValue(
              await db.rawQuery(
                'SELECT COUNT(*) FROM entries WHERE deleted = 0',
              ),
            ) ??
            0;
        final budgetCount =
            Sqflite.firstIntValue(
              await db.rawQuery(
                'SELECT COUNT(*) FROM category_budgets WHERE deleted = 0',
              ),
            ) ??
            0;
        final catCount =
            Sqflite.firstIntValue(
              await db.rawQuery(
                'SELECT COUNT(*) FROM user_categories WHERE deleted = 0',
              ),
            ) ??
            0;
        hasExistingLiveData =
            existingLiveEntryCount > 0 || budgetCount > 0 || catCount > 0;
      } catch (_) {
        // Database may not have tables yet on a brand-new install before init.
      }

      final candidates = <DiscoveredBackupCandidate>[];
      var unsupportedCount = 0;
      var permissionMissing = false;

      // 1. Check existing internal automatic backup directory.
      try {
        final internalFiles = await autoBackup.listBackups();
        for (final file in internalFiles) {
          final inspected = await _inspectLocalFile(
            file,
            source: BackupSourceKind.internalAuto,
            locationLabel: 'Internal app backup',
          );
          if (inspected != null) {
            if (!inspected.isSupportedFormat) unsupportedCount++;
            candidates.add(inspected);
          }
        }
      } catch (_) {
        // Internal directory unavailable or empty; continue checking external.
      }

      // 2. Check configured authorized external folder (Android SAF), if any.
      final folder = await externalStorage.currentFolder();
      if (folder != null) {
        if (!folder.hasAccess) {
          permissionMissing = true;
        } else {
          try {
            final entries = await externalStorage.listBackupsInFolder(
              folder.uri,
            );
            for (final entry in entries) {
              if (entry.sizeBytes <= 0 || entry.sizeBytes > maxBackupBytes) {
                unsupportedCount++;
                candidates.add(
                  DiscoveredBackupCandidate(
                    source: BackupSourceKind.externalFolder,
                    locationLabel: folder.displayName,
                    name: entry.name,
                    pathOrUri: entry.uri,
                    sizeBytes: entry.sizeBytes,
                    modifiedAt: entry.modifiedAt,
                    isSupportedFormat: false,
                    encryptionLabel: 'Unsupported size',
                  ),
                );
                continue;
              }
              candidates.add(
                DiscoveredBackupCandidate(
                  source: BackupSourceKind.externalFolder,
                  locationLabel: folder.displayName,
                  name: entry.name,
                  pathOrUri: entry.uri,
                  sizeBytes: entry.sizeBytes,
                  modifiedAt: entry.modifiedAt,
                ),
              );
            }
          } catch (_) {
            permissionMissing = true;
          }
        }
      }

      final supported = candidates.where((c) => c.isSupportedFormat).toList()
        ..sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));

      if (supported.isNotEmpty) {
        return BackupDiscoveryResult(
          status: BackupDiscoveryStatus.backupFound,
          candidates: supported,
          hasPendingRecovery: pendingRecovery,
          hasExistingLiveData: hasExistingLiveData,
          existingLiveEntryCount: existingLiveEntryCount,
          permissionMissing: permissionMissing,
        );
      }

      if (permissionMissing) {
        return BackupDiscoveryResult(
          status: BackupDiscoveryStatus.permissionRequired,
          hasPendingRecovery: pendingRecovery,
          hasExistingLiveData: hasExistingLiveData,
          existingLiveEntryCount: existingLiveEntryCount,
          permissionMissing: true,
        );
      }

      if (unsupportedCount > 0) {
        return BackupDiscoveryResult(
          status: BackupDiscoveryStatus.unsupportedBackup,
          candidates: candidates,
          hasPendingRecovery: pendingRecovery,
          hasExistingLiveData: hasExistingLiveData,
          existingLiveEntryCount: existingLiveEntryCount,
        );
      }

      return BackupDiscoveryResult(
        status: BackupDiscoveryStatus.noBackupFound,
        hasPendingRecovery: pendingRecovery,
        hasExistingLiveData: hasExistingLiveData,
        existingLiveEntryCount: existingLiveEntryCount,
      );
    } catch (e) {
      return BackupDiscoveryResult(
        status: BackupDiscoveryStatus.discoveryFailed,
        errorMessage: e.toString(),
      );
    }
  }

  /// Scans ONLY the user-selected and authorized external folder.
  Future<List<DiscoveredBackupCandidate>> scanExternalFolder(
    ExternalBackupFolder folder,
  ) async {
    if (!folder.hasAccess) return const [];
    final entries = await externalStorage.listBackupsInFolder(folder.uri);
    return entries
        .where((e) => e.sizeBytes > 0 && e.sizeBytes <= maxBackupBytes)
        .map(
          (entry) => DiscoveredBackupCandidate(
            source: BackupSourceKind.externalFolder,
            locationLabel: folder.displayName,
            name: entry.name,
            pathOrUri: entry.uri,
            sizeBytes: entry.sizeBytes,
            modifiedAt: entry.modifiedAt,
          ),
        )
        .toList();
  }

  Future<DiscoveredBackupCandidate?> _inspectLocalFile(
    File file, {
    required BackupSourceKind source,
    required String locationLabel,
  }) async {
    try {
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file || stat.size <= 0) {
        return null;
      }
      if (stat.size > maxBackupBytes) {
        return DiscoveredBackupCandidate(
          source: source,
          locationLabel: locationLabel,
          name: p.basename(file.path),
          pathOrUri: file.path,
          sizeBytes: stat.size,
          modifiedAt: stat.modified,
          isSupportedFormat: false,
          encryptionLabel: 'Unsupported file size',
          file: file,
        );
      }

      // Lightweight header read (only first 64 bytes; no full read/decryption).
      final headerBytes = <int>[];
      await for (final chunk in file.openRead(0, 64)) {
        headerBytes.addAll(chunk);
        if (headerBytes.length >= 64) break;
      }
      final prefix = utf8.decode(headerBytes, allowMalformed: true);
      final int? formatVersion;
      if (prefix.startsWith('TYFBackup/3') ||
          prefix.contains('"TYFBackup/3"')) {
        formatVersion = 3;
      } else if (prefix.startsWith('TYFBackup/2') ||
          prefix.contains('"TYFBackup/2"')) {
        formatVersion = 2;
      } else if (prefix.startsWith('TYFBackup/1') ||
          prefix.contains('"TYFBackup/1"')) {
        formatVersion = 1;
      } else {
        formatVersion = null;
      }

      final String formatLabel = switch (formatVersion) {
        3 => 'Unencrypted • SHA-256 verified',
        1 || 2 => 'Legacy encrypted (TYFBackup/$formatVersion)',
        _ => 'Unsupported backup format',
      };

      return DiscoveredBackupCandidate(
        source: source,
        locationLabel: locationLabel,
        name: p.basename(file.path),
        pathOrUri: file.path,
        sizeBytes: stat.size,
        modifiedAt: stat.modified,
        formatVersion: formatVersion,
        isSupportedFormat: formatVersion != null,
        encryptionLabel: formatLabel,
        file: file,
      );
    } catch (_) {
      return null;
    }
  }
}
