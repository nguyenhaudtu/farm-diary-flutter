import 'package:material_ui/material_ui.dart';

/// Đếm số trang / hộp thoại / bảng đang mở chồng lên nhau. Dùng cho các nút
/// nổi (chi tiết ca) để tự ẩn khi có màn hình khác phủ lên.
class RouteDepthObserver extends NavigatorObserver {
  static final ValueNotifier<int> depth = ValueNotifier<int>(0);

  void _set(int v) {
    // Có thể được gọi giữa lúc dựng khung hình: hoãn để tránh setState sai lúc.
    Future.microtask(() => depth.value = v < 0 ? 0 : v);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _set(depth.value + 1);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _set(depth.value - 1);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _set(depth.value - 1);
}