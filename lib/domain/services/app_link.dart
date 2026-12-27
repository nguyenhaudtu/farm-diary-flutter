/// Đường dẫn mở app từ bên ngoài (widget màn hình chính, thông báo).
/// `WidgetLink.parse` (home_widget_host.dart) đọc và mở trang tương ứng.
abstract final class AppLink {
  static const _base = 'farmdiary://widget';

  /// Bảng "Cập nhật ca hôm nay".
  static const remind = '$_base/remind';

  /// Chi tiết một ca làm.
  static String shift(String id) =>
      '$_base/shift?id=${Uri.encodeQueryComponent(id)}';
}
