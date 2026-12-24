import 'package:drift/native.dart';
import 'package:farm_diary/core/theme/app_palette.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/state/db_providers.dart';
import 'package:farm_diary/core/theme/app_theme.dart';
import 'package:farm_diary/state/settings/app_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<ProviderContainer> make(Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues(prefs);
    final p = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(p),
      appDatabaseProvider.overrideWithValue(db),
    ]);
    addTearDown(() async {
      c.dispose();
      await db.close();
    });
    return c;
  }

  test('mã hóa / giải mã bảng 5 màu', () {
    final r = AppPalette.byId('ocean').light;
    expect(SchemeRoles.decode(r.encode()), r);
    expect(SchemeRoles.decode('1,2'), isNull);
    expect(SchemeRoles.decode(null), isNull);
  });

  test('id bảng phối không trùng; id lạ → mặc định', () {
    final ids = AppPalette.presets.map((p) => p.id).toSet();
    expect(ids.length, AppPalette.presets.length);
    expect(AppPalette.byId('?').id, AppPalette.defaultId);
  });

  test('ThemeData lấy đúng 5 vai trò', () {
    final r = AppPalette.byId('durian').light;
    final s = AppTheme.schemeOf(r, Brightness.light);
    expect(s.primary, r.accent);
    expect(s.onSurface, r.title);
    expect(s.onSurfaceVariant, r.desc);
    expect(s.outlineVariant, r.divider);
    expect(AppTheme.light(r).cardTheme.color,
        r.content.withValues(alpha: 0.88)); // thẻ kính hơi trong
  });

  test('bản cũ: màu gốc có sẵn → bảng phối tương ứng', () async {
    final c = await make({'settings.seedColor': 0xFF90CAF9});
    expect(c.read(appSettingsProvider).schemeId, 'ocean');
  });

  test('bản cũ: màu gốc tự chọn → Tùy chỉnh, giữ màu Nhấn', () async {
    final c = await make({'settings.seedColor': 0xFF123456});
    final s = c.read(appSettingsProvider);
    expect(s.schemeId, AppPalette.customId);
    expect(s.rolesFor(Brightness.light).accent, const Color(0xFF123456));
  });

  test('chỉnh 1 vai trò → tự sang Tùy chỉnh, lưu lại', () async {
    final c = await make({});
    c.read(appSettingsProvider.notifier).setCustomRole(
        Brightness.dark, SchemeRole.title, const Color(0xFFFF0000));
    final s = c.read(appSettingsProvider);
    expect(s.schemeId, AppPalette.customId);
    expect(s.rolesFor(Brightness.dark).title, const Color(0xFFFF0000));
    final p = await SharedPreferences.getInstance();
    expect(p.getString('settings.scheme.dark'), isNotNull);
  });
}
