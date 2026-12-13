import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../state/settings/app_settings.dart' show sharedPreferencesProvider;
import 'en_strings.dart';

/// Ngôn ngữ giao diện. Tiếng Việt là ngôn ngữ gốc: chuỗi nguồn trong mã là
/// tiếng Việt, bản dịch tra theo đúng chuỗi đó (chưa có bản dịch thì hiện
/// tiếng Việt).
enum AppLang {
  vi('vi', 'Tiếng Việt'),
  en('en', 'English');

  const AppLang(this.code, this.label);
  final String code;
  final String label;

  static AppLang? fromCode(String? c) {
    for (final l in values) {
      if (l.code == c) return l;
    }
    return null;
  }
}

class I18n {
  I18n._();

  /// Ngôn ngữ đang dùng (đặt ở FarmDiaryApp trước khi dựng giao diện).
  static AppLang lang = AppLang.vi;

  static String t(String vi) =>
      lang == AppLang.vi ? vi : (enStrings[vi] ?? vi);

  /// Chuỗi có chỗ trống `{0}`, `{1}`… điền bằng [args].
  static String f(String vi, List<Object?> args) {
    var s = t(vi);
    for (var i = 0; i < args.length; i++) {
      s = s.replaceAll('{$i}', '${args[i]}');
    }
    return s;
  }
}

extension TrString on String {
  /// Dịch chuỗi tiếng Việt sang ngôn ngữ đang dùng.
  String get tr => I18n.t(this);

  /// Dịch rồi điền `{0}`, `{1}`…
  String trf(List<Object?> args) => I18n.f(this, args);
}

/// Ngôn ngữ của hệ thống (test ghi đè thành 'vi').
final systemLanguageProvider = Provider<String>(
    (ref) => PlatformDispatcher.instance.locale.languageCode);

/// Đổi ngôn ngữ: bắt mọi widget dựng lại (giữ nguyên trạng thái, như hot
/// reload) để các chuỗi .tr đọc ngôn ngữ mới.
void _rebuildAllAfterFrame() {
  void visit(Element e) {
    e.markNeedsBuild();
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.addPostFrameCallback((_) {
    WidgetsBinding.instance.rootElement?.visitChildren(visit);
    WidgetsBinding.instance.scheduleFrame();
  });
}

/// Lựa chọn của người dùng (null = theo hệ thống). Lưu cục bộ `ui.lang`.
class LanguageController extends Notifier<AppLang?> {
  static const key = 'ui.lang';

  late SharedPreferences _prefs;

  @override
  AppLang? build() {
    _prefs = ref.watch(sharedPreferencesProvider);
    return AppLang.fromCode(_prefs.getString(key));
  }

  Future<void> set(AppLang? l) async {
    state = l;
    _rebuildAllAfterFrame();
    if (l == null) {
      await _prefs.remove(key);
    } else {
      await _prefs.setString(key, l.code);
    }
  }
}

final languageChoiceProvider =
    NotifierProvider<LanguageController, AppLang?>(LanguageController.new);

/// Ngôn ngữ thực tế đang áp dụng.
final effectiveLanguageProvider = Provider<AppLang>((ref) {
  final c = ref.watch(languageChoiceProvider);
  if (c != null) return c;
  return ref.watch(systemLanguageProvider) == 'vi' ? AppLang.vi : AppLang.en;
});
