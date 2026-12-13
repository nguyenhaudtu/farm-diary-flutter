import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Thanh lọc (ngày tháng, phân loại…) đang hiện hay đã thu gọn do cuộn xuống.
/// Vỏ ứng dụng đặt giá trị theo hướng cuộn; các thanh lọc nghe để co / giãn.
final barsVisibleProvider = Provider<ValueNotifier<bool>>((ref) {
  final n = ValueNotifier<bool>(true);
  ref.onDispose(n.dispose);
  return n;
});

/// Nút "lên đầu trang" đang hiện (để nút nổi khác, vd. tìm kiếm, nằm cao hơn).
final scrollTopShownProvider = Provider<ValueNotifier<bool>>((ref) {
  final n = ValueNotifier<bool>(false);
  ref.onDispose(n.dispose);
  return n;
});

/// Kéo tay ở cuối trang khi các thanh đang ẩn: tiến độ trượt lên theo ngón tay
/// (0..1); null = không kéo. Thả tay: > 0,5 thì hiện hẳn, ngược lại ẩn lại.
final barsDragProvider = Provider<ValueNotifier<double?>>((ref) {
  final n = ValueNotifier<double?>(null);
  ref.onDispose(n.dispose);
  return n;
});
