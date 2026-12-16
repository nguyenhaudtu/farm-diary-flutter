import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';

/// Đổi icon ứng dụng ngoài màn hình chính (Android): bật alias của logo được chọn, tắt
/// các alias còn lại. Nền tảng khác hoặc lỗi → bỏ qua, logo trong app vẫn đổi.
class LauncherIcon {
  static const _channel = MethodChannel('farm_diary/window');

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> apply(String code) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('setLauncherIcon', code);
    } on Object {
      // Máy không hỗ trợ: giữ icon cũ.
    }
  }
}
