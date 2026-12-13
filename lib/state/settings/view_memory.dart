import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_settings.dart';

/// Ghi nhớ trạng thái xem cuối cùng (tab, tab con, kiểu xem/xếp/lọc) để mở
/// lại app đúng chỗ cũ. Chỉ lưu SharedPreferences trên máy (đọc đồng bộ →
/// khung hình đầu đã đúng, không nháy); không ghi bảng `settings` vì đổi
/// rất thường xuyên.
class ViewMemory {
  ViewMemory(this._prefs);

  final SharedPreferences _prefs;

  static const tab = 'ui.view.tab';
  static const diaryMode = 'ui.view.diary';
  static const stockKind = 'ui.view.stock.kind';
  static const moneyTab = 'ui.view.money';
  static const statsTab = 'ui.view.stats';

  /// Chỉ số đã lưu, kẹp trong [0, count).
  int index(String key, int count, {int fallback = 0}) {
    final v = _prefs.getInt(key) ?? fallback;
    return v < 0 || v >= count ? fallback : v;
  }

  void setIndex(String key, int value) {
    if (_prefs.getInt(key) != value) _prefs.setInt(key, value);
  }

  bool flag(String key, {bool fallback = false}) =>
      _prefs.getBool(key) ?? fallback;

  void setFlag(String key, bool value) {
    if (_prefs.getBool(key) != value) _prefs.setBool(key, value);
  }

  String? text(String key) => _prefs.getString(key);

  void setText(String key, String? value) {
    if (value == null) {
      _prefs.remove(key);
    } else if (_prefs.getString(key) != value) {
      _prefs.setString(key, value);
    }
  }
}

final viewMemoryProvider = Provider<ViewMemory>(
  (ref) => ViewMemory(ref.watch(sharedPreferencesProvider)),
);
