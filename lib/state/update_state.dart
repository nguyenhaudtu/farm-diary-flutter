import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../data/system/ota_service.dart';
import 'app_lock.dart';
import 'sync_state.dart';
import '../core/i18n/i18n.dart';

/// Phiên bản đang cài (test ghi đè).
class AppBuild {
  const AppBuild(this.version, this.build);
  final String version;
  final int build;
}

final appBuildProvider = FutureProvider<AppBuild>((ref) async {
  final p = await PackageInfo.fromPlatform();
  return AppBuild(p.version, int.tryParse(p.buildNumber) ?? 0);
});

/// Tự kiểm tra cập nhật sau khi khởi động 3 giây (chỉ Android).
final otaAutoCheckProvider =
    Provider<bool>((ref) => PluginOtaInstaller.supported);

/// Tự hiện "Có gì mới" một lần sau mỗi bản mới: Android và web.
final whatsNewEnabledProvider =
    Provider<bool>((ref) => kIsWeb || ref.watch(otaAutoCheckProvider));

/// Nguồn GitHub Releases (test ghi đè).
final releaseCheckerProvider = Provider<UpdateSource>((ref) {
  final c = http.Client();
  ref.onDispose(c.close);
  return GitHubReleaseChecker(client: c);
});

final otaInstallerProvider =
    Provider<OtaInstaller>((ref) => PluginOtaInstaller());

class UpdateState {
  const UpdateState({
    this.checking = false,
    this.info,
    this.upToDate = false,
    this.error = '',
    this.installing = false,
    this.progress,
    this.installMessage = '',
    this.prompt = 0,
  });

  final bool checking;

  /// Bản mới (null = chưa biết / đã mới nhất).
  final AppUpdateInfo? info;
  final bool upToDate;
  final String error;
  final bool installing;

  /// % đã tải (0–100); null khi chưa biết.
  final int? progress;
  final String installMessage;

  /// Tăng mỗi khi tự kiểm tra thấy bản mới → giao diện mở hộp thoại.
  final int prompt;

  UpdateState copyWith({
    bool? checking,
    Object? info = _keep,
    bool? upToDate,
    String? error,
    bool? installing,
    Object? progress = _keep,
    String? installMessage,
    int? prompt,
  }) =>
      UpdateState(
        checking: checking ?? this.checking,
        info: identical(info, _keep) ? this.info : info as AppUpdateInfo?,
        upToDate: upToDate ?? this.upToDate,
        error: error ?? this.error,
        installing: installing ?? this.installing,
        progress: identical(progress, _keep) ? this.progress : progress as int?,
        installMessage: installMessage ?? this.installMessage,
        prompt: prompt ?? this.prompt,
      );

  static const _keep = Object();
}

class UpdateController extends Notifier<UpdateState> {
  StreamSubscription<OtaProgress>? _sub;

  @override
  UpdateState build() {
    ref.onDispose(() => _sub?.cancel());
    return const UpdateState();
  }

  /// [auto] = kiểm tra nền lúc khởi động: im lặng khi lỗi, mở hộp thoại khi có bản mới.
  Future<void> check({bool auto = false}) async {
    if (state.checking || state.installing) return;
    state = state.copyWith(checking: true, error: '', upToDate: false);
    try {
      final build = await ref.read(appBuildProvider.future);
      // Bản công khai trên GitHub Releases; có cấu hình Apps Script thì hỏi
      // thêm thư mục APK trên Drive. Chọn bản mới nhất.
      final cfg = await ref.read(syncServiceProvider.notifier).config();
      final UpdateSource source = MultiUpdateSource([
        ref.read(releaseCheckerProvider),
        if (cfg.url.trim().isNotEmpty)
          DriveUpdateChecker(ref.read(syncTransportFactoryProvider)(cfg)),
      ]);
      final info = await source.check(build.build);
      // Có bản mới cài được ngay → khóa ghi cho tới khi cập nhật.
      ref.read(appLockProvider.notifier).releaseSeen(info?.build ?? 0);
      state = state.copyWith(
        checking: false,
        info: info,
        upToDate: info == null,
        prompt: info != null && auto ? state.prompt + 1 : state.prompt,
      );
    } on Object catch (e) {
      state = state.copyWith(
        checking: false,
        error: auto ? '' : 'Không kiểm tra được: {0}'.trf(['$e'.replaceFirst('Exception: ', '')]),
      );
    }
  }

  void install() {
    final info = state.info;
    if (info == null || state.installing) return;
    state = state.copyWith(
        installing: true, progress: 0, installMessage: '', error: '');
    _sub?.cancel();
    _sub = ref.read(otaInstallerProvider).install(info.apk).listen(
      (e) {
        switch (e.phase) {
          case OtaPhase.downloading:
            state = state.copyWith(progress: e.percent ?? state.progress);
          case OtaPhase.installing:
            state = state.copyWith(progress: 100, installMessage: 'Đang cài đặt…'.tr);
          case OtaPhase.done:
            state = state.copyWith(installing: false, installMessage: 'Đã cài xong.'.tr);
          case OtaPhase.error:
            state = state.copyWith(installing: false, error: e.message);
        }
      },
      onError: (Object e) =>
          state = state.copyWith(installing: false, error: '$e'),
      onDone: () {
        if (state.installing) state = state.copyWith(installing: false);
      },
    );
  }

  Future<void> cancel() async {
    await ref.read(otaInstallerProvider).cancel();
    await _sub?.cancel();
    state = state.copyWith(installing: false, progress: null, error: 'Đã hủy tải.'.tr);
  }
}

final updateControllerProvider =
    NotifierProvider<UpdateController, UpdateState>(UpdateController.new);