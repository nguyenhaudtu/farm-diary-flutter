import 'dart:async';

/// Phân biệt bấm 1 lần và bấm nhanh 2 lần trên cùng một ô, không làm chậm việc
/// chuyển mục ở lần bấm đầu.
class TapTwice {
  static const window = Duration(milliseconds: 300);

  Timer? _timer;
  int? _key;

  /// [once] chạy khi hết [window] mà không bấm thêm; [twice] chạy ngay ở lần hai.
  void tap(int key, {required void Function() twice, void Function()? once}) {
    final again = _key == key && (_timer?.isActive ?? false);
    _timer?.cancel();
    if (again) {
      _key = null;
      twice();
      return;
    }
    _key = key;
    _timer = Timer(window, once ?? () {});
  }

  void dispose() => _timer?.cancel();
}
