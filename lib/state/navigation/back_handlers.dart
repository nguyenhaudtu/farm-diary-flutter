import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_tab.dart';

/// Mức ưu tiên khi bấm Back (Esc chỉ chạy [overlay]):
/// bảng/hộp thoại (route tự xử lý) → chỉnh bố cục ô → [overlay] (ô tìm
/// kiếm…) → khung chi tiết → [subTab] (về tab con đầu) → về Hôm nay →
/// bấm lần nữa để thoát.
enum BackLevel { overlay, subTab }

class _BackEntry {
  _BackEntry(this.tab, this.level, this.handle);
  final AppTab tab;
  final BackLevel level;
  final bool Function() handle;
}

/// Trang đăng ký việc cần làm khi bấm Back; trả `true` nếu đã xử lý.
class BackHandlers {
  final _entries = <_BackEntry>[];

  /// Trả về hàm hủy đăng ký (gọi trong `dispose`).
  VoidCallback add(AppTab tab, BackLevel level, bool Function() handle) {
    final e = _BackEntry(tab, level, handle);
    _entries.add(e);
    return () => _entries.remove(e);
  }

  /// Chạy lần lượt (mới đăng ký trước) các việc của [tab] ở [level].
  bool run(AppTab tab, BackLevel level) {
    for (final e in _entries.reversed.toList()) {
      if (e.tab == tab && e.level == level && e.handle()) return true;
    }
    return false;
  }
}

final backHandlersProvider = Provider<BackHandlers>((ref) => BackHandlers());
