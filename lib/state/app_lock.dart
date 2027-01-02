import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_build.dart';
import '../core/i18n/i18n.dart';
import '../data/local/app_database.dart';
import 'db_providers.dart';
import 'settings/app_settings.dart' show sharedPreferencesProvider;

/// Bản app đang chạy. [dev] = bản chạy thử: không bao giờ bị khóa và không làm
/// máy khác bị khóa.
class AppGate {
  const AppGate({required this.build, this.dev = false});

  final int build;
  final bool dev;

  /// Gửi kèm mọi lần gọi Apps Script.
  Map<String, Object?> get body => {'build': build, if (dev) 'dev': true};
}

final appGateProvider = Provider<AppGate>(
    (ref) => const AppGate(build: kBuildNumber, dev: !kReleaseMode));

class AppLockState {
  const AppLockState({this.locked = false, this.attempts = 0});

  /// Đã có bản mới hơn: chỉ xem, không ghi được.
  final bool locked;

  /// Tăng mỗi lần có thao tác ghi bị chặn → giao diện nhắc cập nhật.
  final int attempts;
}

/// Khóa ghi khi máy đang dùng bản cũ. Nhớ số bản mới nhất từng biết nên mất
/// mạng vẫn khóa; cài bản mới xong thì tự mở.
class AppLock extends Notifier<AppLockState> {
  /// Số bản tối thiểu do Apps Script báo / số bản mới thấy khi kiểm tra cập nhật.
  static const kServer = 'sys.lock.serverBuild';
  static const kRelease = 'sys.lock.releaseBuild';

  @override
  AppLockState build() {
    final db = ref.watch(appDatabaseProvider);
    db.writeGuard = _guard;
    ref.onDispose(() => db.writeGuard = null);
    return AppLockState(locked: _isLocked());
  }

  bool _isLocked() {
    final gate = ref.read(appGateProvider);
    if (gate.dev) return false;
    final prefs = ref.read(sharedPreferencesProvider);
    return gate.build < (prefs.getInt(kServer) ?? 0) ||
        gate.build < (prefs.getInt(kRelease) ?? 0);
  }

  void _guard() {
    if (!state.locked) return;
    state = AppLockState(locked: true, attempts: state.attempts + 1);
    throw OldAppWriteException(
        'Đã có bản mới, cập nhật ứng dụng để ghi tiếp.'.tr);
  }

  void _save(String key, int build) {
    final prefs = ref.read(sharedPreferencesProvider);
    if ((prefs.getInt(key) ?? 0) == build) return;
    prefs.setInt(key, build);
    final locked = _isLocked();
    if (locked != state.locked) {
      state = AppLockState(locked: locked, attempts: state.attempts);
    }
  }

  /// Apps Script đòi tối thiểu bản [build] (0 = vừa cho máy này đồng bộ).
  void requireByServer(int build) => _save(kServer, build);

  /// Kiểm tra cập nhật thấy bản [build] (0 = đang là bản mới nhất).
  void releaseSeen(int build) => _save(kRelease, build);
}

final appLockProvider =
    NotifierProvider<AppLock, AppLockState>(AppLock.new);
