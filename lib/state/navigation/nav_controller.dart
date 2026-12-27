import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/app_settings.dart';
import 'app_tab.dart';

/// Điều khiển chuyển tab. Giữ [PageController] dùng chung cho PageView,
/// thanh pill (điện thoại) và cột trái (màn rộng).
///
/// Không dùng Riverpod state cho vị trí trang theo từng khung hình: pill đọc
/// trực tiếp [pageController] qua `AnimatedBuilder` để chỉ thanh điều hướng
/// vẽ lại khi vuốt, các trang không rebuild.
class NavController {
  NavController({AppTab initial = AppTab.today})
      : pageController = PageController(initialPage: initial.index),
        currentIndex = ValueNotifier<int>(initial.index);

  /// Thời gian hiệu ứng chuyển trang (đổi theo Cài đặt › tốc độ hiệu ứng).
  static const speeds = [Duration(milliseconds: 640), Duration(milliseconds: 420), Duration(milliseconds: 260)];
  Duration slideDuration = speeds[1];
  static const Curve slideCurve = Curves.easeOutCubic;

  final PageController pageController;

  /// Tab đang chọn (đổi khi trang đã qua nửa đường — `onPageChanged`).
  final ValueNotifier<int> currentIndex;

  /// Vị trí khi ngón tay đang trượt dọc thanh điều hướng: pill đi theo ngón
  /// tay, trang chuyển theo cùng lúc.
  final ValueNotifier<double?> dragPage = ValueNotifier<double?>(null);

  /// Lắng nghe gộp cho pill: vuốt trang + trượt trên thanh.
  late final Listenable pillListenable =
      Listenable.merge([pageController, dragPage, currentIndex]);

  AppTab get currentTab => AppTab.values[currentIndex.value];

  /// Vị trí trang thực (số thực), an toàn khi PageView chưa gắn.
  double get page {
    final drag = dragPage.value;
    if (drag != null) return drag;
    final pc = pageController;
    if (pc.hasClients && pc.positions.length == 1) {
      final pos = pc.position;
      if (pos.hasContentDimensions && pos.hasViewportDimension) {
        return pc.page ?? currentIndex.value.toDouble();
      }
    }
    return currentIndex.value.toDouble();
  }

  void onPageChanged(int index) => currentIndex.value = index;

  /// Bấm tab: trượt tới tab đó (tab xa thì lướt nhanh qua các trang ở giữa).
  /// Bấm liên tục: animation mới ghi đè animation đang chạy.
  void goTo(AppTab tab) => goToIndex(tab.index);

  /// Bấm lại nút của trang đang xem (vỏ ứng dụng gắn: ẩn / hiện các thanh).
  VoidCallback? onReselect;

  /// Bấm một nút trên thanh điều hướng: sang trang đó; đang đứng yên ở đúng
  /// trang đó thì là bấm lại.
  void tapIndex(int index) {
    if (index == currentIndex.value &&
        dragPage.value == null &&
        (page - index).abs() < 0.01) {
      onReselect?.call();
    } else {
      goToIndex(index);
    }
  }

  /// Tab xa: nhanh hơn một chút (vẫn thấy trang lướt qua).
  Duration _durationFor(double distance) => distance <= 1.0
      ? slideDuration
      : Duration(milliseconds: (slideDuration.inMilliseconds * 0.8).round());

  void goToIndex(int index) {
    currentIndex.value = index;
    final pc = pageController;
    if (!pc.hasClients) return;
    final distance = (page - index).abs();
    if (distance < 0.001) return;
    pc.animateToPage(index, duration: _durationFor(distance), curve: slideCurve);
  }

  // ---- Trượt ngón tay trên thanh điều hướng ----
  void dragUpdate(double fractionalPage) {
    _settleTicker?.dispose();
    _settleTicker = null;
    final max = (AppTab.values.length - 1).toDouble();
    final p = fractionalPage.clamp(0.0, max);
    dragPage.value = p;
    // Ngón tay tới tab nào thì trang chuyển tới tab đó ngay.
    final idx = p.round();
    if (idx != currentIndex.value) _slideTo(idx);
  }

  void _slideTo(int index) {
    currentIndex.value = index;
    final pc = pageController;
    if (!pc.hasClients || !pc.position.hasContentDimensions) return;
    final from = pc.page ?? index.toDouble();
    pc.animateToPage(index,
        duration: _durationFor((from - index).abs()), curve: slideCurve);
  }

  /// Nhấc tay: viên nền ở đúng chỗ nhấc, rồi trượt êm về tab được chọn
  /// (cùng thời gian / đường cong với trang) — không giật.
  void dragEnd() {
    final from = dragPage.value;
    if (from == null) return;
    final target = from.round().clamp(0, AppTab.values.length - 1);
    goToIndex(target);
    _settleTicker?.dispose();
    final ms = slideDuration.inMilliseconds;
    late final Ticker t;
    t = Ticker((elapsed) {
      final f = (elapsed.inMilliseconds / ms).clamp(0.0, 1.0);
      dragPage.value = from + (target - from) * slideCurve.transform(f);
      if (f >= 1) {
        t.stop();
        dragPage.value = null;
      }
    });
    _settleTicker = t;
    t.start();
  }

  Ticker? _settleTicker;

  void dragCancel() {
    _settleTicker?.dispose();
    _settleTicker = null;
    dragPage.value = null;
  }
  void dispose() {
    _settleTicker?.dispose();
    pageController.dispose();
    currentIndex.dispose();
    dragPage.dispose();
  }
}

/// Mỗi lần mở app (thoát hẳn / đóng hoàn toàn rồi mở lại) luôn vào tab Hôm nay.
/// Chuyển đa nhiệm (app chạy nền) thì giữ nguyên trang đang xem.
/// Tab mở đầu mỗi lần khởi động app (luôn Hôm nay; kiểm thử ghi đè để mở sẵn tab khác).
final startTabProvider = Provider<AppTab>((ref) => AppTab.today);

final navControllerProvider = Provider<NavController>((ref) {
  final controller = NavController(initial: ref.read(startTabProvider));
  void applySpeed(int s) =>
      controller.slideDuration = NavController.speeds[s.clamp(0, 2)];
  applySpeed(ref.read(appSettingsProvider).pageAnimSpeed);
  ref.listen(appSettingsProvider.select((s) => s.pageAnimSpeed),
      (_, s) => applySpeed(s));
  ref.onDispose(() {
    controller.dispose();
  });
  return controller;
});
