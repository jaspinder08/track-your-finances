import 'dart:async';
import 'dart:typed_data';

import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'auto_backup_service.dart';
import 'backup_key_manager.dart';
import 'backup_repository.dart';
import 'backup_validation.dart';
import '../../core/utils/errors.dart';

const kDriveBackupEnabled = 'drive_backup_enabled';
const kDriveBackupFrequency = 'drive_backup_frequency';
const kDriveBackupRetention = 'drive_backup_retention';
const kDriveWifiOnly = 'drive_backup_wifi_only';
const kLastDriveBackupAt = 'last_drive_backup_at';

/// When the automatic Drive backup last checked for changes (a check with
/// nothing new uploads nothing, but still counts towards the schedule).
const kLastDriveBackupCheckAt = 'last_drive_backup_check_at';
const kLastDriveBackupHash = 'last_drive_backup_hash';
const kLastDriveBackupError = 'last_drive_backup_error';

class DriveBackupEntry {
  const DriveBackupEntry({
    required this.id,
    required this.name,
    required this.createdTime,
    required this.sizeBytes,
    required this.isAutomatic,
    this.formatVersion,
    this.appVersion,
  });

  final String id;
  final String name;
  final DateTime? createdTime;
  final int sizeBytes;
  final bool isAutomatic;
  final String? formatVersion;
  final String? appVersion;
}

/// Abstract Drive storage client for testability without live Google Drive API.
abstract class DriveAppDataClient {
  Future<List<DriveBackupEntry>> listFiles(String accessToken);
  Future<DriveBackupEntry> uploadFile(
    String accessToken, {
    required String name,
    required Uint8List bytes,
    required Map<String, String> appProperties,
  });
  Future<Uint8List> downloadFile(String accessToken, String fileId);
  Future<void> deleteFile(String accessToken, String fileId);
}

class _BearerHttpClient extends http.BaseClient {
  _BearerHttpClient(this._accessToken, [http.Client? inner])
    : _inner = inner ?? http.Client();

  final String _accessToken;
  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers['Authorization'] = 'Bearer $_accessToken';
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}

class GoogleDriveAppDataClient implements DriveAppDataClient {
  const GoogleDriveAppDataClient();

  @override
  Future<List<DriveBackupEntry>> listFiles(String accessToken) async {
    final client = _BearerHttpClient(accessToken);
    try {
      final api = drive.DriveApi(client);
      final res = await api.files.list(
        spaces: 'appDataFolder',
        q: "trashed = false and name contains '.tyfbackup'",
        orderBy: 'createdTime desc',
        $fields: 'files(id,name,createdTime,size,appProperties)',
        pageSize: 50,
      );
      return [
        for (final f in res.files ?? const <drive.File>[])
          if (f.id != null && f.name != null)
            DriveBackupEntry(
              id: f.id!,
              name: f.name!,
              createdTime: f.createdTime,
              sizeBytes: int.tryParse(f.size ?? '') ?? 0,
              isAutomatic: f.appProperties?['tyfManaged'] == 'auto',
              formatVersion: f.appProperties?['tyfFormat'],
              appVersion: f.appProperties?['tyfAppVersion'],
            ),
      ];
    } finally {
      client.close();
    }
  }

  @override
  Future<DriveBackupEntry> uploadFile(
    String accessToken, {
    required String name,
    required Uint8List bytes,
    required Map<String, String> appProperties,
  }) async {
    final client = _BearerHttpClient(accessToken);
    try {
      final api = drive.DriveApi(client);
      final meta = drive.File()
        ..name = name
        ..parents = ['appDataFolder']
        ..appProperties = appProperties;
      final media = drive.Media(Stream.value(bytes), bytes.length);
      final created = await api.files.create(
        meta,
        uploadMedia: media,
        $fields: 'id,name,createdTime,size,appProperties',
      );
      final uploadedSize = int.tryParse(created.size ?? '') ?? bytes.length;
      if (created.id == null || uploadedSize != bytes.length) {
        throw StateError('Drive upload verification failed.');
      }
      return DriveBackupEntry(
        id: created.id!,
        name: created.name ?? name,
        createdTime: created.createdTime,
        sizeBytes: uploadedSize,
        isAutomatic: created.appProperties?['tyfManaged'] == 'auto',
        formatVersion: created.appProperties?['tyfFormat'],
        appVersion: created.appProperties?['tyfAppVersion'],
      );
    } finally {
      client.close();
    }
  }

  @override
  Future<Uint8List> downloadFile(String accessToken, String fileId) async {
    final client = _BearerHttpClient(accessToken);
    try {
      final api = drive.DriveApi(client);
      final media =
          await api.files.get(
                fileId,
                downloadOptions: drive.DownloadOptions.fullMedia,
              )
              as drive.Media;
      final builder = BytesBuilder(copy: false);
      await for (final chunk in media.stream) {
        builder.add(chunk);
        if (builder.length > maxBackupBytes) {
          throw const FormatException(
            'The cloud backup exceeds the supported file size.',
          );
        }
      }
      return builder.takeBytes();
    } finally {
      client.close();
    }
  }

  @override
  Future<void> deleteFile(String accessToken, String fileId) async {
    final client = _BearerHttpClient(accessToken);
    try {
      final api = drive.DriveApi(client);
      await api.files.delete(fileId);
    } finally {
      client.close();
    }
  }
}

/// Manages encrypted `.tyfbackup` uploads, history, retention, and downloads
/// in Google Drive `appDataFolder`.
class DriveBackupService {
  DriveBackupService(
    this.repository,
    this.keyManager,
    this.preferences, {
    DriveAppDataClient? client,
  }) : client = client ?? const GoogleDriveAppDataClient();

  final BackupRepository repository;
  final BackupKeyManager keyManager;
  final SharedPreferences preferences;
  final DriveAppDataClient client;

  bool get enabled => preferences.getBool(kDriveBackupEnabled) == true;

  AutoBackupFrequency get frequency {
    final name = preferences.getString(kDriveBackupFrequency);
    return AutoBackupFrequency.values
            .where((f) => f.name == name)
            .firstOrNull ??
        AutoBackupFrequency.daily;
  }

  int get retention {
    final v = preferences.getInt(kDriveBackupRetention) ?? 5;
    return autoBackupRetentionOptions.contains(v) ? v : 5;
  }

  bool get wifiOnly => preferences.getBool(kDriveWifiOnly) ?? true;

  DateTime? get lastBackupAt =>
      DateTime.tryParse(preferences.getString(kLastDriveBackupAt) ?? '');

  String? get lastError => preferences.getString(kLastDriveBackupError);

  Future<void> setSchedule({
    required bool enabled,
    AutoBackupFrequency? frequency,
    int? retention,
    bool? wifiOnly,
  }) async {
    if (frequency != null) {
      await preferences.setString(kDriveBackupFrequency, frequency.name);
    }
    if (retention != null && autoBackupRetentionOptions.contains(retention)) {
      await preferences.setInt(kDriveBackupRetention, retention);
    }
    if (wifiOnly != null) {
      await preferences.setBool(kDriveWifiOnly, wifiOnly);
    }
    await preferences.setBool(kDriveBackupEnabled, enabled);
  }

  /// True when automatic Drive backups are on and the chosen interval has
  /// passed since the last backup or check.
  bool get isDue {
    if (!enabled) return false;
    final last =
        [
          lastBackupAt,
          DateTime.tryParse(
            preferences.getString(kLastDriveBackupCheckAt) ?? '',
          ),
        ].whereType<DateTime>().fold<DateTime?>(
          null,
          (a, b) => a == null || b.isAfter(a) ? b : a,
        );
    return last == null ||
        DateTime.now().toUtc().isAfter(last.add(frequency.interval));
  }

  /// Runs the automatic Drive backup when it's due. [accessToken] must get a
  /// token without showing any UI (it returns null if it can't). Never
  /// throws: failures are recorded in [lastError].
  Future<bool> runIfDue(Future<String?> Function() accessToken) async {
    if (!isDue || !await keyManager.isConfigured()) return false;
    try {
      final token = await accessToken();
      if (token == null) return false;
      final entry = await uploadBackup(
        token,
        isAutomatic: true,
        skipIfUnchanged: true,
      );
      await preferences.setString(
        kLastDriveBackupCheckAt,
        DateTime.now().toUtc().toIso8601String(),
      );
      return entry != null;
    } catch (_) {
      return false;
    }
  }

  /// Creates, locally verifies, and uploads a backup to Drive.
  /// By default creates an encrypted `TYFBackup/2` snapshot with this phone's
  /// backup key; if [password] is explicitly provided, encodes as legacy
  /// `TYFBackup/1`.
  Future<DriveBackupEntry?> uploadBackup(
    String accessToken, {
    String? password,
    bool isAutomatic = false,
    bool skipIfUnchanged = false,
  }) async {
    try {
      final db = await repository.database.database;
      final version = await repository.appVersion();
      final snapshot = await db.transaction(
        (txn) => repository.capture(txn, version),
      );
      final hash = computeSnapshotContentHash(snapshot);
      if (skipIfUnchanged &&
          preferences.getString(kLastDriveBackupHash) == hash) {
        return null;
      }

      final Uint8List bytes;
      final String formatTag;
      if (password != null && password.isNotEmpty) {
        bytes = await repository.encodeAndVerify(snapshot, password);
        formatTag = '1';
      } else {
        bytes = await repository.encodeAndVerifyEncrypted(
          snapshot,
          await keyManager.requireMaterial(),
        );
        formatTag = '2';
      }

      final entry = await client.uploadFile(
        accessToken,
        name: repository.fileName(snapshot),
        bytes: bytes,
        appProperties: {
          'tyfManaged': isAutomatic ? 'auto' : 'manual',
          'tyfFormat': formatTag,
          'tyfAppVersion': version,
        },
      );

      await preferences.setString(
        kLastDriveBackupAt,
        DateTime.now().toUtc().toIso8601String(),
      );
      await preferences.setString(kLastDriveBackupHash, hash);
      await preferences.remove(kLastDriveBackupError);

      if (isAutomatic) {
        await _pruneAutoBackups(accessToken, protectedId: entry.id);
      }
      return entry;
    } catch (error) {
      await preferences.setString(kLastDriveBackupError, friendlyError(error));
      rethrow;
    }
  }

  Future<void> _pruneAutoBackups(
    String accessToken, {
    String? protectedId,
  }) async {
    try {
      final all = await client.listFiles(accessToken);
      final auto = all.where((e) => e.isAutomatic).toList();
      if (auto.length <= retention) return;
      for (var i = retention; i < auto.length; i++) {
        if (auto[i].id == protectedId) continue;
        await client.deleteFile(accessToken, auto[i].id);
      }
    } catch (_) {}
  }

  Future<List<DriveBackupEntry>> listBackups(String accessToken) =>
      client.listFiles(accessToken);

  Future<Uint8List> downloadBackup(String accessToken, String fileId) =>
      client.downloadFile(accessToken, fileId);

  Future<void> deleteBackup(String accessToken, String fileId) =>
      client.deleteFile(accessToken, fileId);
}
