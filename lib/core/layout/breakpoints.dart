import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

/// Ngưỡng bố cục — giữ đúng quy ước bản PWA (`isWide()`).
class Breakpoints {
  const Breakpoints._();

  /// Màn rộng: cột trái (điều hướng + công cụ + nút Thêm).
  static const double wideMinWidth = 720;
  static const double wideMinHeight = 521;

  /// Vùng nội dung (trừ cụm điều hướng) từ mốc này: Master–Detail, khung
  /// chi tiết mở bên cạnh thay vì bảng trượt lên.
  static const double splitMinWidth = 1000;

  /// Điện thoại xoay ngang: chia khung thu nhỏ, hai cột nút hai bên.
  static const double dualSplitMinWidth = 520;

  static Size _full = Size.zero;

  /// Bản web: trình duyệt thu nhỏ cả cửa sổ khi bàn phím hiện (app gốc thì
  /// báo qua `viewInsets`). Máy tính bảng xoay ngang thấp xuống dưới ngưỡng →
  /// bố cục đổi từ màn rộng sang màn hẹp, ô nhập bị dựng lại, mất tiêu điểm,
  /// bàn phím tắt rồi bật liên tục. Khi đang gõ mà chỉ chiều cao giảm thì giữ
  /// kích thước trước khi bàn phím hiện để chọn bố cục.
  static Size layoutSize(Size size) {
    if (!kIsWeb) return size;
    final ctx = FocusManager.instance.primaryFocus?.context;
    final editing = ctx != null &&
        (ctx.widget is EditableText ||
            ctx.findAncestorStateOfType<EditableTextState>() != null);
    if (editing && size.width == _full.width && size.height < _full.height) {
      return _full;
    }
    _full = size;
    return size;
  }

  /// Điện thoại xoay ngang (thấp hơn màn rộng nhưng đủ ngang).
  static bool isDual(Size size) {
    size = layoutSize(size);
    return size.width > size.height &&
        size.height < wideMinHeight &&
        size.width >= 560;
  }

  static bool isWide(Size size) {
    size = layoutSize(size);
    return (size.width >= wideMinWidth && size.height >= wideMinHeight) ||
        isDual(size);
  }

  /// Màn rộng nhưng đặt dọc: cụm nút thu gọn (icon) bám đáy.
  static bool isPortraitWide(Size size) {
    size = layoutSize(size);
    return isWide(size) && !isDual(size) && size.height > size.width;
  }

  /// Màn lớn đặt ngang: nút chức năng của trang nổi ở góc dưới. Màn lớn đặt
  /// dọc và điện thoại dùng thanh chức năng.
  static bool floatTools(Size size) =>
      isWide(size) && !isDual(size) && !isPortraitWide(size);

  static const double railFull = 90;
  static const double railTools = 56;
  static const double railNav = 64;

  /// Cụm điều hướng nằm cạnh trái? [settingLeft] = cài đặt "cạnh trái"; điện thoại
  /// xoay ngang thì ngược lại (mặc định điều hướng bên phải, công cụ bên trái).
  static bool navOnLeft(Size size, bool settingLeft) =>
      isDual(size) ? !settingLeft : settingLeft;

  /// Độ rộng các cột nút (trái, phải). [navLeft]: cụm điều hướng ở cạnh trái
  /// (cài đặt). Điện thoại xoay ngang: công cụ một bên, điều hướng bên kia
  /// (mặc định điều hướng bên phải).
  static (double, double) railInsets(Size size, {required bool navLeft}) {
    if (!isWide(size)) return (0, 0);
    if (isDual(size)) {
      return navLeft ? (railTools, railNav) : (railNav, railTools);
    }
    return navLeft ? (railFull, 0) : (0, railFull);
  }

  /// Tổng bề rộng các cột nút.
  static double railWidth(Size size) {
    final (l, r) = railInsets(size, navLeft: true);
    return l + r;
  }

  /// Bề rộng vùng trang (sau khi trừ các cột nút).
  static double contentWidth(Size size) => size.width - railWidth(size);

  /// Trang có chia Master–Detail không.
  static bool isSplit(Size size) =>
      contentWidth(size) >= (isDual(size) ? dualSplitMinWidth : splitMinWidth);

  /// Bề rộng khung chi tiết: 38% vùng trang, trong 400–520 px (nhỏ hơn khi
  /// điện thoại xoay ngang).
  static double detailWidth(double contentWidth, {bool compact = false}) =>
      compact
          ? (contentWidth * 0.42).clamp(240.0, 360.0)
          : (contentWidth * 0.38).clamp(400.0, 520.0);
}

extension BreakpointsX on BuildContext {
  bool get isWide => Breakpoints.isWide(MediaQuery.sizeOf(this));

  bool get floatTools => Breakpoints.floatTools(MediaQuery.sizeOf(this));
}


