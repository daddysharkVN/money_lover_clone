import 'dart:async';
import 'dart:io';
import 'package:icloud_storage/icloud_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ICloudSyncService {
  static const String containerId = 'iCloud.com.yourname.moneyloverclone';
  static const String remoteFileName = 'moneylover_backup.sqlite';
  static const String _lastSyncPrefKey = 'icloud_last_sync_epoch';

  Future<void> autoSyncOnLaunch() async {
    if (!Platform.isIOS && !Platform.isMacOS) return;

    try {
      final files = await ICloudStorage.gather(containerId: containerId);
      ICloudFile? remoteBackup;
      for (final f in files) {
        if (f.relativePath == remoteFileName) {
          remoteBackup = f;
          break;
        }
      }

      final prefs = await SharedPreferences.getInstance();
      final lastLocalSyncMs = prefs.getInt(_lastSyncPrefKey) ?? 0;

      if (remoteBackup != null) {
        final remoteModifiedMs = remoteBackup.contentChangeDate.millisecondsSinceEpoch;
        if (remoteModifiedMs > lastLocalSyncMs) {
          await downloadDatabase();
          await prefs.setInt(_lastSyncPrefKey, remoteModifiedMs);
          return;
        }
      }

      await uploadDatabase();
    } catch (_) {
      // Safe fallback when offline or iCloud account is not signed in
    }
  }

  Future<void> uploadDatabase() async {
    if (!Platform.isIOS && !Platform.isMacOS) return;

    final dir = await getApplicationDocumentsDirectory();
    final localFile = File(p.join(dir.path, 'moneylover_clone.sqlite'));
    if (!await localFile.exists()) return;

    final completer = Completer<void>();
    await ICloudStorage.upload(
      containerId: containerId,
      filePath: localFile.path,
      destinationRelativePath: remoteFileName,
      onProgress: (stream) {
        stream.listen(
          (_) {},
          onDone: () async {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setInt(_lastSyncPrefKey, DateTime.now().millisecondsSinceEpoch);
            if (!completer.isCompleted) completer.complete();
          },
          onError: (e) {
            if (!completer.isCompleted) completer.completeError(e);
          },
        );
      },
    );
    return completer.future;
  }

  Future<void> downloadDatabase() async {
    if (!Platform.isIOS && !Platform.isMacOS) return;

    final dir = await getApplicationDocumentsDirectory();
    final localPath = p.join(dir.path, 'moneylover_clone.sqlite');

    final completer = Completer<void>();
    await ICloudStorage.download(
      containerId: containerId,
      relativePath: remoteFileName,
      destinationFilePath: localPath,
      onProgress: (stream) {
        stream.listen(
          (_) {},
          onDone: () {
            if (!completer.isCompleted) completer.complete();
          },
          onError: (e) {
            if (!completer.isCompleted) completer.completeError(e);
          },
        );
      },
    );
    return completer.future;
  }
}

