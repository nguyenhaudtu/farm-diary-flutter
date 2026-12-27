import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Các thanh đang hiện hay đã thu gọn do cuộn xuống. Vỏ ứng dụng đặt giá trị
/// theo hướng cuộn.
final barsVisibleProvider = Provider<ValueNotifier<bool>>((ref) {
  final n = ValueNotifier<bool>(true);
  ref.onDispose(n.dispose);
  return n;
});

/// Bấm lại nút điều hướng của trang đang xem: ẩn thanh công cụ + thanh chức
/// năng cho tới khi bấm lần nữa hoặc sang trang khác. Thanh điều hướng vẫn hiện.
final barsTapHiddenProvider = Provider<ValueNotifier<bool>>((ref) {
  final n = ValueNotifier<bool>(false);
  ref.onDispose(n.dispose);
  return n;
});

/// Một thanh của trang có đang hiện không: gộp ẩn do bấm nút điều hướng và ẩn
/// do cuộn. Tham số = thanh đó có ẩn theo cuộn không (Cài đặt).
final pageBarShownProvider =
    Provider.family<ValueListenable<bool>, bool>((ref, onScroll) {
  final scroll = ref.watch(barsVisibleProvider);
  final tap = ref.watch(barsTapHiddenProvider);
  bool now() => !tap.value && (!onScroll || scroll.value);
  final n = ValueNotifier<bool>(now());
  void sync() => n.value = now();
  scroll.addListener(sync);
  tap.addListener(sync);
  ref.onDispose(() {
    scroll.removeListener(sync);
    tap.removeListener(sync);
    n.dispose();
  });
  return n;
});

/// Nút "lên đầu trang" đang hiện (để nút nổi khác, vd. tìm kiếm, nằm cao hơn).
final scrollTopShownProvider = Provider<ValueNotifier<bool>>((ref) {
  final n = ValueNotifier<bool>(false);
  ref.onDispose(n.dispose);
  return n;
});
