import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../data/local/id_gen.dart';
import '../data/repositories/settings_repository.dart';

/// Danh tính máy này trong danh sách máy của Sheet. Lưu ở `sys.device.*`
/// (chỉ trên máy; xóa dữ liệu máy thì đổi id mới).
class DeviceIdentity {
  const DeviceIdentity({
    required this.id,
    required this.name,
    required this.platform,
    this.app = '',
  });

  static const kId = 'sys.device.id';
  static const kName = 'sys.device.name';

  final String id;
  final String name;
  final String platform;
  final String app;

  Map<String, Object?> toJson() =>
      {'id': id, 'name': name, 'platform': platform, 'app': app};

  /// Nền tảng đang chạy: Android / iOS / Web / Windows…
  static String get currentPlatform {
    if (kIsWeb) return 'Web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'Android',
      TargetPlatform.iOS => 'iOS',
      TargetPlatform.windows => 'Windows',
      TargetPlatform.macOS => 'macOS',
      TargetPlatform.linux => 'Linux',
      TargetPlatform.fuchsia => 'Fuchsia',
    };
  }

  static String? _app;
  static bool _asked = false;

  /// Phiên bản app: lấy nền một lần, không chờ (lần đồng bộ đầu có thể trống).
  static String _appVersion() {
    if (!_asked) {
      _asked = true;
      PackageInfo.fromPlatform()
          .then((p) => _app = '${p.version}+${p.buildNumber}')
          .catchError((Object _) => _app = '');
    }
    return _app ?? '';
  }

  static Future<DeviceIdentity> load(SettingsRepository s) async {
    var id = await s.get<String>(kId);
    if (id == null || id.isEmpty) {
      id = 'dev_${IdGen.next()}';
      await s.set(kId, id);
    }
    final name = (await s.get<String>(kName))?.trim();
    return DeviceIdentity(
      id: id,
      name: name == null || name.isEmpty ? currentPlatform : name,
      platform: currentPlatform,
      app: _appVersion(),
    );
  }

  static Future<void> rename(SettingsRepository s, String name) =>
      s.set(kName, name.trim());
}
