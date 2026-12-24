import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/format/vn_format.dart';
import '../../core/platform/launcher_icon.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/glass_style.dart';
import '../../domain/services/day_reminder.dart';
import '../db_providers.dart';
import '../../core/i18n/i18n.dart';

/// Được override trong main() sau khi `SharedPreferences.getInstance()`.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('Override sharedPreferencesProvider'),
);

/// Cạnh đặt cụm điều hướng dọc trên màn rộng (thao tác 1 tay).
enum NavSide {
  left('Trái'),
  right('Phải');

  const NavSide(this._label);
  final String _label;
  String get label => _label.tr;

  NavSide get flipped => this == left ? right : left;

  static NavSide fromName(String? name) =>
      name == right.name ? right : left;
}

/// Vị trí thanh 4 tab trên điện thoại.
enum TabBarPos {
  bottom('Dưới'),
  top('Trên');

  const TabBarPos(this._label);
  final String _label;
  String get label => _label.tr;

  static TabBarPos fromName(String? name) =>
      name == top.name ? top : bottom;
}

@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.schemeId = AppPalette.defaultId,
    this.customLight,
    this.customDark,
    this.swipeBetweenPages = true,
    this.navSide = NavSide.left,
    this.tabBarPos = TabBarPos.bottom,
    this.autoHideBars = true,
    this.blur = true,
    this.swipeTile = true,
    this.dayRemindOn = true,
    this.dayRemindMinutes = DayReminder.defaultMinutes,
    this.remindChannel = 'both',
    this.toolOrder = const [],
    this.shownTools = const {},
    this.hideNavOnScroll = false,
    this.hideHeaderOnScroll = true,
    this.glass = true,
    this.glassClear = GlassStyle.defaultClear,
    this.glassBlur = GlassStyle.defaultSigma,
    this.glassLight = GlassStyle.defaultLight,
    this.glassShadow = GlassStyle.defaultShadow,
    this.navBlur = 14,
    this.navOpacity = 0.8,
    this.pageAnimSpeed = 1,
    this.dateFormat = 'dmy',
    this.logo = 'notebook',
    this.scrollTopButton = true,
    this.alwaysOpenPane = false,
    this.freeLayout = false,
    this.iconStripWide = false,
  });

  final ThemeMode themeMode;
  /// Bảng phối màu đang dùng (id trong [AppPalette.presets] hoặc `custom`).
  final String schemeId;

  /// Bảng tự phối (Sáng / Tối); null = lấy theo bảng có sẵn đầu tiên.
  final SchemeRoles? customLight;
  final SchemeRoles? customDark;

  /// Bảng tự phối hiện tại (chưa phối thì mượn bảng mặc định).
  SchemeRoles customOf(Brightness b) => b == Brightness.dark
      ? (customDark ?? AppPalette.byId(null).dark)
      : (customLight ?? AppPalette.byId(null).light);

  /// 5 màu đang dùng cho chế độ [b].
  SchemeRoles rolesFor(Brightness b) => schemeId == AppPalette.customId
      ? customOf(b)
      : AppPalette.byId(schemeId).of(b);
  final bool swipeBetweenPages;
  final NavSide navSide;
  final TabBarPos tabBarPos;

  /// Điện thoại: cuộn xuống ẩn thanh công cụ + thanh tab, cuộn lên hiện lại.
  final bool autoHideBars;

  /// Hiệu ứng làm mờ nền thanh điều hướng điện thoại.
  final bool blur;

  /// Vuốt ngang ô ca để Xong / Nhân bản.
  final bool swipeTile;

  /// Nhắc ca làm hằng ngày: bật / tắt và giờ nhắc (số phút từ 0h).
  final bool dayRemindOn;
  final int dayRemindMinutes;

  /// Kênh nhắc từng ca Chưa làm / Đang làm: `app` (thông báo app),
  /// `calendar` (Google Calendar qua Apps Script) hoặc `both`.
  final String remindChannel;

  bool get remindByApp => remindChannel != 'calendar';
  bool get remindByCalendar => remindChannel != 'app';

  /// Thứ tự nút thanh công cụ (tên ShellTool); thiếu thì thêm theo mặc định.
  final List<String> toolOrder;

  /// Công cụ tùy chọn (Cẩm nang, Công thức) đang hiện trên thanh công cụ.
  final Set<String> shownTools;

  /// Cuộn xuống ẩn luôn thanh điều hướng (cùng thanh tab / lọc).
  final bool hideNavOnScroll;

  /// Điện thoại: cuộn xuống ẩn luôn tên trang + thanh công cụ trên cùng.
  final bool hideHeaderOnScroll;

  /// Giao diện Kính (true) hoặc Phẳng như bản cũ.
  final bool glass;

  /// Kính, dùng chung cho thẻ, thanh điều hướng và popup: độ trong suốt (0-1),
  /// độ mờ nền (0-24), ánh sáng nền (0-1).
  final double glassClear;
  final double glassBlur;
  final double glassLight;

  /// Đổ bóng của widget, thẻ (0-1).
  final double glassShadow;

  GlassStyle get glassStyle => GlassStyle(
        on: glass,
        clear: glassClear,
        sigma: glassBlur,
        light: glassLight,
        shadow: glassShadow,
        flatNavAlpha: blur ? navOpacity : 1,
        flatNavSigma: blur ? navBlur : 0,
      );

  /// Độ mờ nền (0-24) và độ đục (0.2-1) của thanh điều hướng.
  final double navBlur;
  final double navOpacity;

  /// Tốc độ hiệu ứng chuyển trang: 0 chậm, 1 vừa, 2 nhanh.
  final int pageAnimSpeed;

  /// Kiểu hiển thị ngày: dmy, dmy-, ymd, dm, dmyy.
  final String dateFormat;

  /// Logo ứng dụng (mã `AppLogo`), đổi cả icon ngoài màn hình chính trên Android.
  final String logo;

  /// Nút "lên đầu trang" khi cuộn tới cuối.
  final bool scrollTopButton;

  /// Màn hình rộng: luôn giữ chỗ khung chi tiết bên phải (tắt = chỉ mở khi
  /// chạm một ô, như trang Hôm nay).
  final bool alwaysOpenPane;

  /// Xếp ô tự do: ô giữ đúng chỗ đã thả (không tự dồn / giãn).
  final bool freeLayout;

  /// Màn hình lớn: thanh chức năng thành cột icon nằm cùng phía thanh điều hướng
  /// (điện thoại xoay ngang luôn dùng cột icon).
  final bool iconStripWide;

  AppSettings copyWith({
    ThemeMode? themeMode,
    String? schemeId,
    SchemeRoles? customLight,
    SchemeRoles? customDark,
    bool? swipeBetweenPages,
    NavSide? navSide,
    TabBarPos? tabBarPos,
    bool? autoHideBars,
    bool? blur,
    bool? swipeTile,
    bool? dayRemindOn,
    int? dayRemindMinutes,
    String? remindChannel,
    List<String>? toolOrder,
    Set<String>? shownTools,
    bool? hideNavOnScroll,
    bool? hideHeaderOnScroll,
    bool? glass,
    double? glassClear,
    double? glassBlur,
    double? glassLight,
    double? glassShadow,
    double? navBlur,
    double? navOpacity,
    int? pageAnimSpeed,
    String? dateFormat,
    String? logo,
    bool? scrollTopButton,
    bool? alwaysOpenPane,
    bool? freeLayout,
    bool? iconStripWide,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      schemeId: schemeId ?? this.schemeId,
      customLight: customLight ?? this.customLight,
      customDark: customDark ?? this.customDark,
      swipeBetweenPages: swipeBetweenPages ?? this.swipeBetweenPages,
      navSide: navSide ?? this.navSide,
      tabBarPos: tabBarPos ?? this.tabBarPos,
      autoHideBars: autoHideBars ?? this.autoHideBars,
      blur: blur ?? this.blur,
      swipeTile: swipeTile ?? this.swipeTile,
      dayRemindOn: dayRemindOn ?? this.dayRemindOn,
      dayRemindMinutes: dayRemindMinutes ?? this.dayRemindMinutes,
      remindChannel: remindChannel ?? this.remindChannel,
      toolOrder: toolOrder ?? this.toolOrder,
      shownTools: shownTools ?? this.shownTools,
      hideNavOnScroll: hideNavOnScroll ?? this.hideNavOnScroll,
      hideHeaderOnScroll: hideHeaderOnScroll ?? this.hideHeaderOnScroll,
      glass: glass ?? this.glass,
      glassClear: glassClear ?? this.glassClear,
      glassBlur: glassBlur ?? this.glassBlur,
      glassLight: glassLight ?? this.glassLight,
      glassShadow: glassShadow ?? this.glassShadow,
      navBlur: navBlur ?? this.navBlur,
      navOpacity: navOpacity ?? this.navOpacity,
      pageAnimSpeed: pageAnimSpeed ?? this.pageAnimSpeed,
      dateFormat: dateFormat ?? this.dateFormat,
      logo: logo ?? this.logo,
      scrollTopButton: scrollTopButton ?? this.scrollTopButton,
      alwaysOpenPane: alwaysOpenPane ?? this.alwaysOpenPane,
      freeLayout: freeLayout ?? this.freeLayout,
      iconStripWide: iconStripWide ?? this.iconStripWide,
    );
  }
}

class AppSettingsController extends Notifier<AppSettings> {
  static const _kMode = 'settings.themeMode';
  static const _kSeed = 'settings.seedColor'; // bản cũ: một màu gốc
  static const _kScheme = 'settings.scheme';
  static const _kCustomLight = 'settings.scheme.light';
  static const _kCustomDark = 'settings.scheme.dark';
  static const _kSwipe = 'settings.swipe';

  /// Cùng tên khóa với bảng `settings` (`ui.*` = chỉ lưu trên máy).
  static const kNavSide = 'ui.navSide';
  static const kTabBarPos = 'ui.tabBarPos';
  static const kAutoHide = 'ui.autoHideBars';
  static const kBlur = 'ui.blur';
  static const kSwipeTile = 'ui.swipeTile';
  static const kDayRemindOn = 'ui.dayRemind.on';
  static const kDayRemindAt = 'ui.dayRemind.at';
  /// Khóa KHÔNG có `ui.` → đồng bộ lên Sheet để Apps Script đọc.
  static const kRemindChannel = 'remindChannel';
  static const kSyncDayOn = 'remind.dayOn';
  static const kSyncDayAt = 'remind.dayAt';
  static const kToolOrder = 'ui.toolOrder';
  static const kShownTools = 'ui.tools.shown';
  static const kHideNav = 'ui.hideNav';
  static const kHideHeader = 'ui.hideHeader';
  static const kGlass = 'ui.glass';
  static const kGlassClear = 'ui.glass.clear';
  static const kGlassBlur = 'ui.glass.blur';
  static const kGlassLight = 'ui.glass.light';
  static const kGlassShadow = 'ui.glass.shadow';
  static const kNavBlur = 'ui.navBlur';
  static const kNavOpacity = 'ui.navOpacity';
  static const kPageAnim = 'ui.pageAnim';
  static const kDateFormat = 'ui.dateFormat';
  static const kLogo = 'ui.logo';
  static const kScrollTop = 'ui.scrollTop';
  static const kAlwaysPane = 'ui.alwaysPane';
  static const kFreeLayout = 'ui.freeLayout';
  static const kIconStrip = 'ui.iconStrip';

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  AppSettings build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    VnFormat.dateStyle = prefs.getString(kDateFormat) ?? 'dmy';
    _watchSynced();
    final modeIndex = prefs.getInt(_kMode) ?? ThemeMode.system.index;
    final seed = prefs.getInt(_kSeed);
    // Bản cũ chọn màu gốc: đổi sang bảng phối gần nhất; màu tự chọn → Tùy
    // chỉnh với màu Nhấn là màu đó.
    final legacyCustom = prefs.getString(_kScheme) == null &&
        seed != null &&
        AppPalette.fromLegacySeed(seed) == null;
    final schemeId = prefs.getString(_kScheme) ??
        (legacyCustom
            ? AppPalette.customId
            : (AppPalette.fromLegacySeed(seed) ?? AppPalette.defaultId));
    SchemeRoles? custom(String key, SchemeRoles base) =>
        SchemeRoles.decode(prefs.getString(key)) ??
        (legacyCustom ? base.withRole(SchemeRole.accent, Color(seed)) : null);
    return AppSettings(
      themeMode: ThemeMode.values[modeIndex.clamp(0, ThemeMode.values.length - 1)],
      schemeId: schemeId,
      customLight: custom(_kCustomLight, AppPalette.byId(null).light),
      customDark: custom(_kCustomDark, AppPalette.byId(null).dark),
      swipeBetweenPages: prefs.getBool(_kSwipe) ?? true,
      // Đọc đồng bộ từ prefs → khung hình đầu đã đúng cạnh, không nháy.
      navSide: NavSide.fromName(prefs.getString(kNavSide)),
      tabBarPos: TabBarPos.fromName(prefs.getString(kTabBarPos)),
      autoHideBars: prefs.getBool(kAutoHide) ?? true,
      // Web (nhất là Safari iOS): blur nền vẽ lại mỗi khung hình khi cuộn → giật;
      // mặc định tắt, vẫn bật lại được trong Cài đặt.
      blur: prefs.getBool(kBlur) ?? !kIsWeb,
      swipeTile: prefs.getBool(kSwipeTile) ?? true,
      dayRemindOn: prefs.getBool(kDayRemindOn) ?? true,
      dayRemindMinutes:
          (prefs.getInt(kDayRemindAt) ?? DayReminder.defaultMinutes)
              .clamp(0, 24 * 60 - 1),
      remindChannel: switch (prefs.getString(kRemindChannel)) {
        'app' => 'app',
        'calendar' => 'calendar',
        _ => 'both',
      },
      toolOrder: (prefs.getString(kToolOrder) ?? '')
          .split(',')
          .where((e) => e.isNotEmpty)
          .toList(),
      shownTools: (prefs.getString(kShownTools) ?? '')
          .split(',')
          .where((e) => e.isNotEmpty)
          .toSet(),
      hideNavOnScroll: prefs.getBool(kHideNav) ?? false,
      hideHeaderOnScroll: prefs.getBool(kHideHeader) ?? true,
      glass: prefs.getBool(kGlass) ?? true,
      glassClear: (prefs.getDouble(kGlassClear) ?? GlassStyle.defaultClear)
          .clamp(0, 1)
          .toDouble(),
      // Web: mặc định không làm mờ (blur khi cuộn gây giật), vẫn chỉnh được.
      glassBlur: (prefs.getDouble(kGlassBlur) ??
              (kIsWeb ? 0 : GlassStyle.defaultSigma))
          .clamp(0, GlassStyle.maxSigma)
          .toDouble(),
      glassLight: (prefs.getDouble(kGlassLight) ?? GlassStyle.defaultLight)
          .clamp(0, 1)
          .toDouble(),
      glassShadow:
          (prefs.getDouble(kGlassShadow) ?? GlassStyle.defaultShadow)
              .clamp(0, 1)
              .toDouble(),
      navBlur: (prefs.getDouble(kNavBlur) ?? 14).clamp(0, 24).toDouble(),
      navOpacity:
          (prefs.getDouble(kNavOpacity) ?? 0.8).clamp(0, 1).toDouble(),
      pageAnimSpeed: (prefs.getInt(kPageAnim) ?? 1).clamp(0, 2),
      dateFormat: prefs.getString(kDateFormat) ?? 'dmy',
      logo: prefs.getString(kLogo) ?? 'notebook',
      scrollTopButton: prefs.getBool(kScrollTop) ?? true,
      alwaysOpenPane: prefs.getBool(kAlwaysPane) ?? false,
      freeLayout: prefs.getBool(kFreeLayout) ?? false,
      iconStripWide: prefs.getBool(kIconStrip) ?? false,
    );
  }

  /// Cài đặt nhắc được đồng bộ giữa các thiết bị: theo dõi bảng settings,
  /// khi máy khác đổi (kéo về qua đồng bộ) thì cập nhật state + prefs.
  void _watchSynced() {
    try {
      final repo = ref.read(settingsRepositoryProvider);
      final subs = [
        repo.watch<String>(kRemindChannel).listen((v) {
          if (v == null ||
              !const {'app', 'calendar', 'both'}.contains(v) ||
              v == state.remindChannel) {
            return;
          }
          _prefs.setString(kRemindChannel, v);
          state = state.copyWith(remindChannel: v);
        }),
        repo.watch<bool>(kSyncDayOn).listen((v) {
          if (v == null || v == state.dayRemindOn) return;
          _prefs.setBool(kDayRemindOn, v);
          state = state.copyWith(dayRemindOn: v);
        }),
        repo.watch<num>(kSyncDayAt).listen((v) {
          final m = v?.toInt().clamp(0, 24 * 60 - 1);
          if (m == null || m == state.dayRemindMinutes) return;
          _prefs.setInt(kDayRemindAt, m);
          state = state.copyWith(dayRemindMinutes: m);
        }),
      ];
      ref.onDispose(() {
        for (final s in subs) {
          s.cancel();
        }
      });
    } on Object {
      // Chưa có cơ sở dữ liệu (một số bài kiểm thử): bỏ qua.
    }
  }

  /// Ghi khóa `ui.*`: prefs (đọc đồng bộ khi mở app) + bảng settings
  /// (khóa ui.* không đẩy lên Sheets).
  void _saveUi(String key, Object value) {
    if (value is bool) {
      _prefs.setBool(key, value);
    } else {
      _prefs.setString(key, '$value');
    }
    ref
        .read(settingsRepositoryProvider)
        .set(key, value)
        .catchError((Object _) {});
  }

  void setThemeMode(ThemeMode mode) {
    state = state.copyWith(themeMode: mode);
    _prefs.setInt(_kMode, mode.index);
  }

  void setScheme(String id) {
    state = state.copyWith(schemeId: id);
    _prefs.setString(_kScheme, id);
  }

  /// Đổi một màu của bảng tự phối (chế độ [b]); tự chuyển sang Tùy chỉnh.
  void setCustomRole(Brightness b, SchemeRole role, Color c) {
    final next = state.customOf(b).withRole(role, c);
    _saveCustom(b, next);
  }

  /// Chép bảng có sẵn [id] vào bảng tự phối (cả Sáng và Tối) để chỉnh tiếp.
  void copyToCustom(String id) {
    final p = AppPalette.byId(id);
    _saveCustom(Brightness.light, p.light);
    _saveCustom(Brightness.dark, p.dark);
  }

  void _saveCustom(Brightness b, SchemeRoles r) {
    final dark = b == Brightness.dark;
    state = dark
        ? state.copyWith(schemeId: AppPalette.customId, customDark: r)
        : state.copyWith(schemeId: AppPalette.customId, customLight: r);
    _prefs.setString(_kScheme, AppPalette.customId);
    _prefs.setString(dark ? _kCustomDark : _kCustomLight, r.encode());
  }

  void resetScheme() => setScheme(AppPalette.defaultId);

  void setSwipe(bool enabled) {
    state = state.copyWith(swipeBetweenPages: enabled);
    _prefs.setBool(_kSwipe, enabled);
  }

  void setNavSide(NavSide side) {
    if (side == state.navSide) return;
    state = state.copyWith(navSide: side);
    _saveUi(kNavSide, side.name);
  }

  void toggleNavSide() => setNavSide(state.navSide.flipped);

  void setTabBarPos(TabBarPos pos) {
    if (pos == state.tabBarPos) return;
    state = state.copyWith(tabBarPos: pos);
    _saveUi(kTabBarPos, pos.name);
  }

  void setAutoHideBars(bool enabled) {
    if (enabled == state.autoHideBars) return;
    state = state.copyWith(autoHideBars: enabled);
    _saveUi(kAutoHide, enabled);
  }

  void setScrollTopButton(bool on) {
    if (on == state.scrollTopButton) return;
    state = state.copyWith(scrollTopButton: on);
    _saveUi(kScrollTop, on);
  }

  void setFreeLayout(bool on) {
    if (on == state.freeLayout) return;
    state = state.copyWith(freeLayout: on);
    _saveUi(kFreeLayout, on);
  }

  void setAlwaysOpenPane(bool on) {
    if (on == state.alwaysOpenPane) return;
    state = state.copyWith(alwaysOpenPane: on);
    _saveUi(kAlwaysPane, on);
  }

  void setIconStripWide(bool on) {
    if (on == state.iconStripWide) return;
    state = state.copyWith(iconStripWide: on);
    _saveUi(kIconStrip, on);
  }

  void setBlur(bool on) {
    if (on == state.blur) return;
    state = state.copyWith(blur: on);
    _saveUi(kBlur, on);
  }

  void setSwipeTile(bool on) {
    if (on == state.swipeTile) return;
    state = state.copyWith(swipeTile: on);
    _saveUi(kSwipeTile, on);
  }

  void setToolOrder(List<String> order) {
    state = state.copyWith(toolOrder: order);
    _saveUi(kToolOrder, order.join(','));
  }

  /// Ẩn / hiện một công cụ tùy chọn trên thanh công cụ.
  void setToolShown(String name, bool on) {
    final next = {...state.shownTools};
    on ? next.add(name) : next.remove(name);
    state = state.copyWith(shownTools: next);
    _saveUi(kShownTools, next.join(','));
  }

  void setHideNavOnScroll(bool on) {
    if (on == state.hideNavOnScroll) return;
    state = state.copyWith(hideNavOnScroll: on);
    _saveUi(kHideNav, on);
  }

  void setHideHeaderOnScroll(bool on) {
    if (on == state.hideHeaderOnScroll) return;
    state = state.copyWith(hideHeaderOnScroll: on);
    _saveUi(kHideHeader, on);
  }

  void setGlass(bool on) {
    if (on == state.glass) return;
    state = state.copyWith(glass: on);
    _saveUi(kGlass, on);
  }

  /// Lưu các thanh chỉnh kính (gọi khi thả tay, vì đổi là dựng lại cả theme).
  void setGlassLook(
      {double? clear, double? blur, double? light, double? shadow}) {
    state = state.copyWith(
      glassClear: clear?.clamp(0, 1).toDouble(),
      glassBlur: blur?.clamp(0, GlassStyle.maxSigma).toDouble(),
      glassLight: light?.clamp(0, 1).toDouble(),
      glassShadow: shadow?.clamp(0, 1).toDouble(),
    );
    _prefs.setDouble(kGlassClear, state.glassClear);
    _prefs.setDouble(kGlassBlur, state.glassBlur);
    _prefs.setDouble(kGlassLight, state.glassLight);
    _prefs.setDouble(kGlassShadow, state.glassShadow);
  }

  void setNavBlur(double v) {
    state = state.copyWith(navBlur: v.clamp(0, 24).toDouble());
    _prefs.setDouble(kNavBlur, state.navBlur);
  }

  void setNavOpacity(double v) {
    state = state.copyWith(navOpacity: v.clamp(0, 1).toDouble());
    _prefs.setDouble(kNavOpacity, state.navOpacity);
  }

  void setPageAnimSpeed(int v) {
    final s = v.clamp(0, 2);
    if (s == state.pageAnimSpeed) return;
    state = state.copyWith(pageAnimSpeed: s);
    _prefs.setInt(kPageAnim, s);
  }

  void setDateFormat(String code) {
    if (code == state.dateFormat) return;
    state = state.copyWith(dateFormat: code);
    VnFormat.dateStyle = code;
    _prefs.setString(kDateFormat, code);
  }

  void setLogo(String code) {
    if (code == state.logo) return;
    state = state.copyWith(logo: code);
    _prefs.setString(kLogo, code);
    LauncherIcon.apply(code);
  }

  void setDayRemindOn(bool on) {
    if (on == state.dayRemindOn) return;
    state = state.copyWith(dayRemindOn: on);
    _prefs.setBool(kDayRemindOn, on);
    ref
        .read(settingsRepositoryProvider)
        .set(kSyncDayOn, on)
        .catchError((Object _) {});
  }

  /// Đổi kênh nhắc ca; ghi vào bảng settings (đồng bộ) để Apps Script đọc.
  void setRemindChannel(String ch) {
    if (ch == state.remindChannel) return;
    state = state.copyWith(remindChannel: ch);
    _prefs.setString(kRemindChannel, ch);
    ref
        .read(settingsRepositoryProvider)
        .set(kRemindChannel, ch)
        .catchError((Object _) {});
  }

  void setDayRemindMinutes(int minutes) {
    final m = minutes.clamp(0, 24 * 60 - 1);
    if (m == state.dayRemindMinutes) return;
    state = state.copyWith(dayRemindMinutes: m);
    _prefs.setInt(kDayRemindAt, m);
    ref
        .read(settingsRepositoryProvider)
        .set(kSyncDayAt, m)
        .catchError((Object _) {});
  }
}

final appSettingsProvider =
    NotifierProvider<AppSettingsController, AppSettings>(
  AppSettingsController.new,
);
