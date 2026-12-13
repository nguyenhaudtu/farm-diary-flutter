import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';

import '../../domain/services/changelog.dart';
import '../sync/sync_transport.dart';

/// Nội dung `version.json` trên máy chủ cập nhật.
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.version,
    required this.build,
    required this.apk,
    this.notes = '',
  });

  final String version;
  final int build;

  /// Địa chỉ tải APK (đã đổi sang tuyệt đối).
  final String apk;
  final String notes;

  /// Đọc `{version, build, apk, notes}`; [base] = địa chỉ file JSON để đổi
  /// đường dẫn tương đối của `apk`.
  static AppUpdateInfo? parse(String text, Uri base) {
    try {
      final j = jsonDecode(text);
      if (j is! Map) return null;
      final build = j['build'] is num
          ? (j['build'] as num).toInt()
          : int.tryParse('${j['build']}');
      final apk = '${j['apk'] ?? ''}'.trim();
      if (build == null || apk.isEmpty) return null;
      return AppUpdateInfo(
        version: '${j['version'] ?? ''}',
        build: build,
        apk: base.resolve(apk).toString(),
        notes: _notes(j['notes']),
      );
    } catch (_) {
      return null;
    }
  }

  static String _notes(Object? n) => n is List
      ? n.map((e) => '$e').join('\n')
      : '${n ?? ''}'.trim();
}

/// Nguồn thông tin bản mới.
abstract class UpdateSource {
  Future<AppUpdateInfo?> check(int currentBuild);
}

/// Nguồn Drive: Apps Script (action `appUpdate`) tìm file `apk-release(N).apk`mới nhất trong thư mục Drive
/// `NhatKyNongNghiep/APK` kèm `changelog.txt`.
class DriveUpdateChecker implements UpdateSource {
  DriveUpdateChecker(this.transport);

  final SyncTransport transport;

  @override
  Future<AppUpdateInfo?> check(int currentBuild) async {
    final r = await transport.call('appUpdate');
    final build = r['build'] is num
        ? (r['build'] as num).toInt()
        : int.tryParse('${r['build']}') ?? 0;
    final apk = '${r['apk'] ?? ''}'.trim();
    if (build <= currentBuild || apk.isEmpty) return null;
    final log = Changelog.parse('${r['changelog'] ?? ''}');
    final fresh = Changelog.between(log, currentBuild, build);
    final version = log.isNotEmpty ? log.first.version : '${r['version'] ?? build}';
    return AppUpdateInfo(
      version: version,
      build: build,
      apk: apk,
      notes: fresh.isEmpty ? '' : Changelog.toNotes(fresh),
    );
  }
}

/// Kiểm tra bản mới: so `build` với bản đang cài.
class UpdateChecker implements UpdateSource {
  UpdateChecker({http.Client? client, Uri? source})
      : _client = client ?? http.Client(),
        source = source ?? defaultSource;

  static final defaultSource =
      Uri.parse('https://farm-diary.pages.dev/app/version.json');

  final http.Client _client;
  final Uri source;

  /// Bản mới hơn [currentBuild], hoặc null nếu đã mới nhất. Ném lỗi khi
  /// không đọc được (để nút "Kiểm tra" báo cho người dùng).
  @override
  Future<AppUpdateInfo?> check(int currentBuild) async {
    final res = await _client.get(source).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception('Máy chủ cập nhật trả mã ${res.statusCode}.');
    }
    final info = AppUpdateInfo.parse(utf8.decode(res.bodyBytes), source);
    if (info == null) throw Exception('Không đọc được thông tin phiên bản.');
    return info.build > currentBuild ? info : null;
  }
}

enum OtaPhase { downloading, installing, done, error }

class OtaProgress {
  const OtaProgress(this.phase, {this.percent, this.message = ''});

  final OtaPhase phase;
  final int? percent;
  final String message;
}

/// Tải và cài APK (Android).
abstract class OtaInstaller {
  Stream<OtaProgress> install(String url);
  Future<void> cancel();
}

class PluginOtaInstaller implements OtaInstaller {
  final _ota = OtaUpdate();

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Stream<OtaProgress> install(String url) => _ota
          .execute(url, destinationFilename: 'farm-diary.apk')
          .map((e) {
        switch (e.status) {
          case OtaStatus.DOWNLOADING:
            return OtaProgress(OtaPhase.downloading,
                percent: int.tryParse(e.value ?? ''));
          case OtaStatus.INSTALLING:
            return const OtaProgress(OtaPhase.installing);
          case OtaStatus.INSTALLATION_DONE:
            return const OtaProgress(OtaPhase.done);
          case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
            return const OtaProgress(OtaPhase.error,
                message: 'Chưa cho phép cài ứng dụng từ nguồn này.');
          case OtaStatus.CANCELED:
            return const OtaProgress(OtaPhase.error, message: 'Đã hủy tải.');
          case OtaStatus.ALREADY_RUNNING_ERROR:
            return const OtaProgress(OtaPhase.error,
                message: 'Đang có một lần tải khác.');
          case OtaStatus.CHECKSUM_ERROR:
          case OtaStatus.DOWNLOAD_ERROR:
          case OtaStatus.INTERNAL_ERROR:
          case OtaStatus.INSTALLATION_ERROR:
            return OtaProgress(OtaPhase.error,
                message: 'Không tải / cài được bản cập nhật. ${e.value ?? ''}'
                    .trim());
        }
      });

  @override
  Future<void> cancel() => _ota.cancel();
}
