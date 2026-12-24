import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/layout/breakpoints.dart';

import '../../../core/format/money_input_formatter.dart';
import '../../../core/format/vn_format.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/glass_style.dart';
import '../../widgets/app_backdrop.dart';
import '../../widgets/glass.dart';
import '../../../domain/models/farm_enums.dart';
import '../../../domain/services/day_reminder.dart';
import '../../../domain/services/work_type_config.dart';
import '../../../state/work_type_config.dart';
import '../../../state/day_reminder_scheduler.dart';
import '../../../state/db_providers.dart';
import '../../../state/settings/app_settings.dart';
import '../../../state/sync_state.dart';
import '../../forms/form_kit.dart';
import '../../shell/day_reminder.dart';
import 'connect_sections.dart' show GroupHeaderLite;
import '../../../core/i18n/i18n.dart';
import '../../widgets/language_picker.dart';
import '../../widgets/app_logo.dart';
import '../../../core/platform/launcher_icon.dart';
import '../../widgets/seg_label.dart';
import '../../widgets/app_popups.dart';

// ============================================================== Giao diện

class AppearanceSection extends ConsumerWidget {
  const AppearanceSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final ctrl = ref.read(appSettingsProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupHeaderLite('Ngôn ngữ'.tr),
        const LanguagePicker(),
        const SizedBox(height: 8),
        SegmentedButton<ThemeMode>(
          style: segStyle,
          segments: [
            ButtonSegment(
              value: ThemeMode.system,
              label: segLabel('Hệ thống'.tr),
              icon: segNarrow(context) ? null : const Icon(Icons.brightness_auto_rounded),
            ),
            ButtonSegment(
              value: ThemeMode.light,
              label: segLabel('Sáng'.tr),
              icon: segNarrow(context) ? null : const Icon(Icons.light_mode_rounded),
            ),
            ButtonSegment(
              value: ThemeMode.dark,
              label: segLabel('Tối'.tr),
              icon: segNarrow(context) ? null : const Icon(Icons.dark_mode_rounded),
            ),
          ],
          selected: {settings.themeMode},
          showSelectedIcon: false,
          onSelectionChanged: (s) => ctrl.setThemeMode(s.first),
        ),
        GroupHeaderLite('Logo ứng dụng'.tr),
        const _LogoPicker(),
        GroupHeaderLite('Kiểu giao diện'.tr),
        const _GlassSection(),
        GroupHeaderLite('Màu giao diện'.tr),
        const _SchemePicker(),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: ctrl.resetScheme,
            icon: const Icon(Icons.restart_alt_rounded),
            label: Text('Về mặc định'.tr),
          ),
        ),
      ],
    );
  }
}

/// Kính / Phẳng và bốn thanh chỉnh kính. Kéo thì chỉ hình minh họa đổi, thả tay mới
/// áp dụng cho cả app (đổi là dựng lại toàn bộ theme).
class _GlassSection extends ConsumerStatefulWidget {
  const _GlassSection();

  @override
  ConsumerState<_GlassSection> createState() => _GlassSectionState();
}

class _GlassSectionState extends ConsumerState<_GlassSection> {
  double? _clear, _blur, _light, _shadow;

  void _commit() {
    ref
        .read(appSettingsProvider.notifier)
        .setGlassLook(
            clear: _clear, blur: _blur, light: _light, shadow: _shadow);
    setState(() => _clear = _blur = _light = _shadow = null);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appSettingsProvider);
    final ctrl = ref.read(appSettingsProvider.notifier);
    final theme = Theme.of(context);
    final clear = _clear ?? s.glassClear;
    final blur = _blur ?? s.glassBlur;
    final light = _light ?? s.glassLight;
    final shadow = _shadow ?? s.glassShadow;
    String pct(double v) => '${(v * 100).round()}%';
    final note = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final style = GlassStyle(
        on: true, clear: clear, sigma: blur, light: light, shadow: shadow);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<bool>(
          style: segStyle,
          segments: [
            ButtonSegment(value: true, label: segLabel('Kính'.tr)),
            ButtonSegment(value: false, label: segLabel('Phẳng'.tr)),
          ],
          selected: {s.glass},
          showSelectedIcon: false,
          onSelectionChanged: (v) => ctrl.setGlass(v.first),
        ),
        if (!s.glass)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
                'Giao diện phẳng như bản cũ. Độ mờ của thanh điều hướng chỉnh ở mục Điều hướng.'
                    .tr,
                style: note),
          )
        else ...[
          const SizedBox(height: 10),
          Theme(
            data: theme.brightness == Brightness.dark
                ? AppTheme.dark(s.rolesFor(Brightness.dark), glass: style)
                : AppTheme.light(s.rolesFor(Brightness.light), glass: style),
            child: const _NavPreview(),
          ),
          const SizedBox(height: 4),
          _LabeledSlider(
            label: 'Độ trong suốt'.tr,
            value: clear,
            min: 0,
            max: 1,
            display: pct,
            onChanged: (v) => setState(() => _clear = v),
            onChangeEnd: (_) => _commit(),
          ),
          _LabeledSlider(
            label: 'Độ mờ nền'.tr,
            value: blur / GlassStyle.maxSigma,
            min: 0,
            max: 1,
            display: pct,
            onChanged: (v) => setState(() => _blur = v * GlassStyle.maxSigma),
            onChangeEnd: (_) => _commit(),
          ),
          _LabeledSlider(
            label: 'Ánh sáng nền'.tr,
            value: light,
            min: 0,
            max: 1,
            display: pct,
            onChanged: (v) => setState(() => _light = v),
            onChangeEnd: (_) => _commit(),
          ),
          _LabeledSlider(
            label: 'Đổ bóng widget'.tr,
            value: shadow,
            min: 0,
            max: 1,
            display: pct,
            onChanged: (v) => setState(() => _shadow = v),
            onChangeEnd: (_) => _commit(),
          ),
          Text(
              kIsWeb
                  ? 'Áp dụng cho thẻ, thanh điều hướng và popup. Bản web tăng độ mờ có thể làm cuộn giật.'
                      .tr
                  : 'Áp dụng cho thẻ, thanh điều hướng và popup; màu lấy theo bảng màu giao diện.'
                      .tr,
              style: note),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => ctrl.setGlassLook(
                clear: GlassStyle.defaultClear,
                blur: kIsWeb ? 0 : GlassStyle.defaultSigma,
                light: GlassStyle.defaultLight,
                shadow: GlassStyle.defaultShadow,
              ),
              icon: const Icon(Icons.restart_alt_rounded),
              label: Text('Kính về mặc định'.tr),
            ),
          ),
        ],
      ],
    );
  }
}

/// Chọn logo: đổi hình trong app và (Android) icon ngoài màn hình chính.
class _LogoPicker extends ConsumerWidget {
  const _LogoPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cur = AppLogo.of(ref.watch(appSettingsProvider.select((s) => s.logo)));
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final l in AppLogo.values)
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () =>
                    ref.read(appSettingsProvider.notifier).setLogo(l.code),
                child: Container(
                  width: 84,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: l == cur ? scheme.primary : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: Column(children: [
                    AppLogoView(l, size: 64),
                    const SizedBox(height: 4),
                    Text(l.label.tr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12)),
                  ]),
                ),
              ),
          ],
        ),
        if (LauncherIcon.supported)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Đổi cả icon ngoài màn hình chính; launcher có thể mất vài giây để cập nhật.'.tr,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

// ============================================================== Điều hướng

/// Mọi cài đặt của thanh điều hướng 4 tab và các thanh kính nổi (thanh chức năng,
/// thanh lọc, ô tìm kiếm Cài đặt dùng chung blur / độ mờ).
class NavBarSection extends ConsumerWidget {
  const NavBarSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final ctrl = ref.read(appSettingsProvider.notifier);
    // Chỉ hiện mục hợp với cỡ màn hình hiện tại; mục dùng chung luôn hiện.
    final wide = Breakpoints.isWide(MediaQuery.sizeOf(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!wide) ...[
          if (!settings.glass) ...[
            const _NavPreview(),
            const SizedBox(height: 8),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Ẩn thanh điều hướng khi cuộn'.tr),
            subtitle: Text(
                'Cuộn xuống ẩn luôn thanh điều hướng 4 tab (cùng thanh lọc); cuộn lên hoặc chạm cuối trang thì hiện lại, vừa khít nội dung.'.tr),
            value: settings.hideNavOnScroll,
            onChanged: ctrl.setHideNavOnScroll,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Ẩn tên trang & thanh công cụ khi cuộn'.tr),
            subtitle: Text(
                'Cuộn xuống ẩn luôn dòng tên trang và các nút công cụ phía trên để xem được nhiều nội dung hơn; cuộn lên hoặc về đầu trang thì hiện lại.'.tr),
            value: settings.hideHeaderOnScroll,
            onChanged: ctrl.setHideHeaderOnScroll,
          ),
        ],
        if (wide)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Thanh chức năng dạng icon hai bên'.tr),
            subtitle: Text(
                'Màn hình lớn: thanh chức năng thành cột icon nằm cùng phía thanh điều hướng. Điện thoại xoay ngang luôn dùng kiểu này.'.tr),
            value: settings.iconStripWide,
            onChanged: ctrl.setIconStripWide,
          ),
        // Kính: độ mờ / trong suốt chỉnh chung ở Giao diện.
        if (!settings.glass) ...[
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Hiệu ứng làm mờ (Blur)'.tr),
          subtitle: Text(kIsWeb
              ? 'Làm mờ nền phía sau thanh điều hướng 4 tab. Bản web (nhất là iPhone) bật sẽ làm cuộn giật, nên mặc định tắt.'.tr
              : 'Làm mờ nền phía sau thanh điều hướng 4 tab.'.tr),
          value: settings.blur,
          onChanged: ctrl.setBlur,
        ),
        _LabeledSlider(
          label: 'Độ mờ nền'.tr,
          value: settings.navBlur / 24,
          min: 0,
          max: 1,
          display: (v) => '${(v * 100).round()}%',
          onChanged: (v) => ctrl.setNavBlur(v * 24),
        ),
        _LabeledSlider(
          label: 'Độ trong suốt'.tr,
          value: 1 - settings.navOpacity,
          min: 0,
          max: 1,
          display: (v) => '${(v * 100).round()}%',
          onChanged: (v) => ctrl.setNavOpacity(1 - v),
        ),
        ],
        GroupHeaderLite('Tốc độ hiệu ứng chuyển trang'.tr),
        SegmentedButton<int>(
          style: segStyle,
          segments: [
            ButtonSegment(value: 0, label: segLabel('Chậm'.tr)),
            ButtonSegment(value: 1, label: segLabel('Vừa'.tr)),
            ButtonSegment(value: 2, label: segLabel('Nhanh'.tr)),
          ],
          selected: {settings.pageAnimSpeed},
          showSelectedIcon: false,
          onSelectionChanged: (s) => ctrl.setPageAnimSpeed(s.first),
        ),
      ],
    );
  }
}

// ======================================================= Cử chỉ

class NavigationSection extends ConsumerWidget {
  const NavigationSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final ctrl = ref.read(appSettingsProvider.notifier);
    final theme = Theme.of(context);
    final wide = Breakpoints.isWide(MediaQuery.sizeOf(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Xếp ô tự do'.tr),
          subtitle: Text(
              'Các ô thông tin giữ đúng chỗ bạn thả (không tự dồn lên). Bật / tắt cũng có ở thanh Chỉnh bố cục.'.tr),
          value: settings.freeLayout,
          onChanged: ctrl.setFreeLayout,
        ),
        if (wide) ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('Cụm điều hướng dọc (tablet, màn hình lớn)'.tr,
              style: theme.textTheme.titleSmall),
        ),
        SegmentedButton<NavSide>(
          style: segStyle,
          segments: [
            ButtonSegment(
              value: NavSide.left,
              label: segLabel('Trái'.tr),
              icon: segNarrow(context) ? null : const Icon(Icons.align_horizontal_left_rounded),
            ),
            ButtonSegment(
              value: NavSide.right,
              label: segLabel('Phải'.tr),
              icon: segNarrow(context) ? null : const Icon(Icons.align_horizontal_right_rounded),
            ),
          ],
          selected: {settings.navSide},
          showSelectedIcon: false,
          onSelectionChanged: (s) => ctrl.setNavSide(s.first),
        ),
        const SizedBox(height: 10),
        _RailPreview(onLeft: settings.navSide == NavSide.left),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'Đặt thanh công cụ, 4 tab và nút Thêm sát tay đang cầm máy. Đổi nhanh bằng nút mũi tên hai chiều trên cụm điều hướng.'.tr,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Luôn mở cửa sổ bên phải'.tr),
          subtitle: Text(
              'Màn hình rộng: giữ sẵn khung chi tiết ở các tab. Tắt thì các ô trải kín và khung chỉ mở khi chạm một ô (Nhật ký luôn giữ khung).'.tr),
          value: settings.alwaysOpenPane,
          onChanged: ctrl.setAlwaysOpenPane,
        ),
        ],
        if (!wide) ...[
        GroupHeaderLite('Thanh chức năng (điện thoại)'.tr),
        SegmentedButton<TabBarPos>(
          style: segStyle,
          segments: [
            ButtonSegment(
              value: TabBarPos.bottom,
              label: segLabel('Dưới'.tr),
              icon: segNarrow(context) ? null : const Icon(Icons.vertical_align_bottom_rounded),
            ),
            ButtonSegment(
              value: TabBarPos.top,
              label: segLabel('Trên'.tr),
              icon: segNarrow(context) ? null : const Icon(Icons.vertical_align_top_rounded),
            ),
          ],
          selected: {settings.tabBarPos},
          showSelectedIcon: false,
          onSelectionChanged: (s) => ctrl.setTabBarPos(s.first),
        ),
        const SizedBox(height: 10),
        _BarPosPreview(top: settings.tabBarPos == TabBarPos.top),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'Thanh Tuần / Tháng / Ca làm / Thống kê (Nhật ký), Phân thuốc / Vật tư (Kho)… Thanh điều hướng 4 tab luôn nằm dưới.'.tr,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Ẩn thanh lọc khi cuộn xuống'.tr),
          subtitle: Text(
              'Thanh lọc ngày tháng, phân loại nằm dưới thanh chức năng. Cuộn lên hoặc kéo nhẹ ở đầu trang để hiện lại.'.tr),
          value: settings.autoHideBars,
          onChanged: ctrl.setAutoHideBars,
        ),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Nút lên đầu trang'.tr),
          subtitle: Text('Hiện khi cuộn tới cuối trang dài.'.tr),
          value: settings.scrollTopButton,
          onChanged: ctrl.setScrollTopButton,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Vuốt ngang để chuyển trang'.tr),
          value: settings.swipeBetweenPages,
          onChanged: ctrl.setSwipe,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Vuốt ô ca'.tr),
          subtitle: Text('Vuốt phải: Xong / Chưa làm · vuốt trái: Nhân bản.'.tr),
          value: settings.swipeTile,
          onChanged: ctrl.setSwipeTile,
        ),
      ],
    );
  }
}

// ======================================================= Nhắc ca hằng ngày

class DayRemindSection extends ConsumerWidget {
  const DayRemindSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appSettingsProvider);
    final ctrl = ref.read(appSettingsProvider.notifier);
    final theme = Theme.of(context);

    Future<void> pickTime() async {
      final t = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(
            hour: s.dayRemindMinutes ~/ 60, minute: s.dayRemindMinutes % 60),
        helpText: 'Giờ nhắc ca làm'.tr,
      );
      if (t != null) ctrl.setDayRemindMinutes(t.hour * 60 + t.minute);
    }

    Future<void> test() async {
      final messenger = ScaffoldMessenger.of(context);
      final port = ref.read(notificationPortProvider);
      try {
        final ok = await port.requestPermission();
        if (!ok) {
          showToast(messenger,
              'Chưa được cấp quyền thông báo. Bật trong Cài đặt hệ thống của máy.'.tr);
          return;
        }
        await port.showNow('Nhật ký nông nghiệp'.tr, 'Thông báo thử: nhắc ca làm hằng ngày hoạt động.'.tr);
        showToast(messenger, 'Đã gửi thông báo thử.'.tr);
      } on Object catch (e) {
        showToast(messenger, 'Không gửi được thông báo: {0}'.trf([e]));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Nhắc cập nhật ca làm'.tr),
          subtitle: Text(
              'Đến giờ nhắc, nếu còn ca Chưa làm / Đang làm thì báo và mở bảng cập nhật nhanh. Thông báo vẫn hiện khi tắt app (Android).'.tr,
              style: theme.textTheme.bodySmall),
          value: s.dayRemindOn,
          onChanged: ctrl.setDayRemindOn,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          enabled: s.dayRemindOn,
          leading: const Icon(Icons.schedule_rounded),
          title: Text('Giờ nhắc'.tr),
          trailing: Text(DayReminder.hhmm(s.dayRemindMinutes),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          onTap: s.dayRemindOn ? pickTime : null,
        ),
        const SizedBox(height: 8),
        Text('Kênh nhắc từng ca (Chưa làm / Đang làm)'.tr,
            style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: 'app', label: segLabel('Thông báo app'.tr)),
            ButtonSegment(
                value: 'calendar', label: segLabel('Google Calendar'.tr)),
            ButtonSegment(value: 'both', label: segLabel('Cả hai'.tr)),
          ],
          style: segStyle,
          selected: {s.remindChannel},
          onSelectionChanged: (v) async {
            final messenger = ScaffoldMessenger.of(context);
            ctrl.setRemindChannel(v.first);
            final err = await ref.read(syncServiceProvider.notifier).resyncCalendar();
            showToast(messenger,
                err ?? 'Đã cập nhật lịch Google theo kênh mới.'.tr);
          },
        ),
        const SizedBox(height: 4),
        Text(
            'Google Calendar: sự kiện 6:30 ngày của ca, do Apps Script tạo khi đồng bộ.'.tr,
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        buttonRow([
            OutlinedButton.icon(
              onPressed: () => showDayReminder(context),
              icon: const Icon(Icons.today_outlined),
              label: segLabel('Xem ca hôm nay'.tr),
            ),
            OutlinedButton.icon(
              onPressed: test,
              icon: const Icon(Icons.notifications_none_rounded),
              label: segLabel('Gửi thử thông báo'.tr),
            ),
        ]),
      ],
    );
  }
}

// ======================================================= Loại công việc

class WorkTypesSection extends ConsumerStatefulWidget {
  const WorkTypesSection({super.key});

  @override
  ConsumerState<WorkTypesSection> createState() => _WorkTypesSectionState();
}

class _WorkTypesSectionState extends ConsumerState<WorkTypesSection> {
  final _add = TextEditingController();

  @override
  void dispose() {
    _add.dispose();
    super.dispose();
  }

  Future<void> _save(WorkTypeConfig c) =>
      ref.read(settingsRepositoryProvider).set(workTypesKey, c.toJsonString());

  Future<void> _addType(WorkTypeConfig c) async {
    final messenger = ScaffoldMessenger.of(context);
    final name = _add.text.trim();
    if (name.isEmpty) return;
    if (c.hasLabel(name)) {
      showToast(messenger, 'Loại "{0}" đã có.'.trf([name]));
      return;
    }
    await _save(c.add(name));
    _add.clear();
  }

  Future<void> _rename(WorkTypeConfig c, String code, String current) async {
    final messenger = ScaffoldMessenger.of(context);
    final ctl = TextEditingController(text: current);
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Sửa tên loại công việc'.tr),
        content: TextField(
          controller: ctl,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: 'Tên'.tr),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Hủy'.tr)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Lưu'.tr)),
        ],
      ),
    );
    final name = ctl.text.trim();
    ctl.dispose();
    if (ok != true || name.isEmpty || name == current) return;
    if (c.hasLabel(name, except: code)) {
      showToast(messenger, 'Loại "{0}" đã có.'.trf([name]));
      return;
    }
    await _save(c.rename(code, name));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = ref.watch(workTypeConfigProvider).value ?? const WorkTypeConfig();
    final rows = <(String, String, bool)>[
      for (final t in WorkType.values) (t.code, c.renamed[t.code] ?? t.label, false),
      for (final e in c.custom.entries) (e.key, e.value, true),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Danh sách này hiện ở form Thêm ca làm. Tắt công tắc để ẩn một loại; loại tự thêm có thể xóa. Ca cũ vẫn giữ nguyên loại việc đã ghi.'.tr,
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        for (final (code, label, custom) in rows)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Switch(
              value: !c.hidden.contains(code),
              onChanged: (_) => _save(c.toggleHidden(code)),
            ),
            title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: custom ? Text('Tự thêm'.tr) : null,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Sửa tên'.tr,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _rename(c, code, label),
                ),
                if (custom)
                  IconButton(
                    tooltip: 'Xóa'.tr,
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => _save(c.remove(code)),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _add,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                    isDense: true, hintText: 'Thêm loại công việc mới'.tr),
                onSubmitted: (_) => _addType(c),
              ),
            ),
            IconButton(
              tooltip: 'Thêm loại công việc'.tr,
              icon: const Icon(Icons.add_rounded),
              onPressed: () => _addType(c),
            ),
          ],
        ),
      ],
    );
  }
}
// ================================================================ Định dạng

class FormatSection extends ConsumerStatefulWidget {
  const FormatSection({super.key});

  @override
  ConsumerState<FormatSection> createState() => _FormatSectionState();
}

class _FormatSectionState extends ConsumerState<FormatSection> {
  final _controller = TextEditingController(text: '1.250.000');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final parsed = VnFormat.parseMoney(_controller.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text('Kiểu hiển thị ngày'.tr),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (code, label) in VnFormat.dateStyles)
              ChoiceChip(
                label: Text('$label  (${VnFormat.styled(now, code)})'),
                selected: ref.watch(appSettingsProvider.select((s) => s.dateFormat)) == code,
                onSelected: (_) =>
                    ref.read(appSettingsProvider.notifier).setDateFormat(code),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text('Ngày: {0} · {1}'.trf([VnFormat.date(now), VnFormat.fullDate(now)])),
        Text('Tiền: {0} · {1}'.trf([VnFormat.money(1234567), VnFormat.moneyCompact(1300000)])),
        const SizedBox(height: 12),
        TextField(
          controller: _controller,
          keyboardType: TextInputType.number,
          inputFormatters: const [MoneyInputFormatter()],
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: 'Thử ô nhập tiền'.tr,
            suffixText: 'đ'.tr,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 4),
        Text('Giá trị đọc được: {0}'.trf([parsed ?? '—'])),
      ],
    );
  }
}

// =============================================================== Dữ liệu mẫu


class DemoSection extends ConsumerWidget {
  const DemoSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.dataset_outlined),
          title: Text('Nạp dữ liệu mẫu'.tr),
          subtitle: Text('Thêm lô, kho, ca làm, chi phí mẫu để thử. Xóa lại ở nút bên dưới.'.tr),
          onTap: () async {
            final messenger = ScaffoldMessenger.of(context);
            await ref.read(demoSeederProvider).run();
            messenger.showSnackBar(
                SnackBar(content: Text('Đã nạp dữ liệu mẫu'.tr)));
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.delete_sweep_outlined, color: scheme.error),
          title: Text('Xóa dữ liệu mẫu'.tr, style: TextStyle(color: scheme.error)),
          subtitle: Text(
              'Chỉ xóa các dòng do "Nạp dữ liệu mẫu" tạo ra; dữ liệu bạn tự nhập được giữ nguyên. Không hoàn tác được.'.tr),
          onTap: () async {
            final messenger = ScaffoldMessenger.of(context);
            final seeder = ref.read(demoSeederProvider);
            final n = await seeder.countDemoRows();
            if (!context.mounted) return;
            if (n == 0) {
              showToast(messenger, 'Không có dữ liệu mẫu để xóa.'.tr);
              return;
            }
            final ok = await showAppDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text('Xóa dữ liệu mẫu?'.tr),
                content: Text(
                    'Sẽ xóa {0} dòng dữ liệu mẫu (lô, kho, ca, chi phí…). Dữ liệu bạn tự nhập không bị ảnh hưởng.'.trf([n])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text('Hủy'.tr)),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text('Xóa'.tr)),
                ],
              ),
            );
            if (ok != true) return;
            final done = await seeder.clear();
            showToast(messenger, 'Đã xóa {0} dòng dữ liệu mẫu.'.trf([done]));
          },
        ),
      ],
    );
  }
}
// ================================================================== Phụ

/// Ô xem trước một bảng phối: nền thẻ, tiêu đề, mô tả, đường kẻ, chấm nhấn.
class _SchemeTile extends StatelessWidget {
  const _SchemeTile({
    required this.name,
    required this.roles,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String name;
  final SchemeRoles roles;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final r = roles;
    final ring = Theme.of(context).colorScheme.primary;
    return Tooltip(
      message: name,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
            color: r.content,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? ring : r.divider,
              width: selected ? 2.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration:
                      BoxDecoration(color: r.accent, shape: BoxShape.circle),
                  child: icon == null
                      ? null
                      : Icon(icon, size: 10, color: r.content),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: r.title,
                        fontWeight: FontWeight.w700,
                        fontSize: 13),
                  ),
                ),
                if (selected)
                  Icon(Icons.check_circle_rounded, size: 16, color: r.accent),
              ]),
              const SizedBox(height: 6),
              Container(height: 1, color: r.divider),
              const SizedBox(height: 6),
              Text(
                'Mô tả'.tr,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: r.desc, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chọn bảng phối màu: các bảng có sẵn + Tùy chỉnh (đổi từng vai trò màu
/// của chế độ Sáng / Tối đang hiển thị).
class _SchemePicker extends ConsumerWidget {
  const _SchemePicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appSettingsProvider);
    final ctrl = ref.read(appSettingsProvider.notifier);
    final b = Theme.of(context).brightness;
    final custom = s.schemeId == AppPalette.customId;
    final tiles = [
      for (final p in AppPalette.presets)
        _SchemeTile(
          name: p.name.tr,
          roles: p.of(b),
          selected: s.schemeId == p.id,
          onTap: () => ctrl.setScheme(p.id),
        ),
      _SchemeTile(
        name: 'Tùy chỉnh'.tr,
        roles: s.customOf(b),
        selected: custom,
        icon: Icons.tune_rounded,
        onTap: () => ctrl.setScheme(AppPalette.customId),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(builder: (context, c) {
          final cols = (c.maxWidth / 120).floor().clamp(2, 5);
          final w = (c.maxWidth - 8 * (cols - 1)) / cols;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final t in tiles) SizedBox(width: w, child: t)],
          );
        }),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: !custom
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        (b == Brightness.dark
                                ? 'Đang chỉnh bản Tối. Đổi sang Sáng ở trên để chỉnh bản Sáng.'
                                : 'Đang chỉnh bản Sáng. Đổi sang Tối ở trên để chỉnh bản Tối.')
                            .tr,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                      for (final role in SchemeRole.values)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(role.label.tr),
                          trailing: Container(
                            width: 36,
                            height: 26,
                            decoration: BoxDecoration(
                              color: s.customOf(b).of(role),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outline),
                            ),
                          ),
                          onTap: () async {
                            final c = await showAppDialog<Color>(
                              context: context,
                              builder: (_) => _ColorDialog(
                                  initial: s.customOf(b).of(role)),
                            );
                            if (c != null) ctrl.setCustomRole(b, role, c);
                          },
                        ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: PopupMenuButton<String>(
                          tooltip: 'Chép từ bảng có sẵn'.tr,
                          onSelected: ctrl.copyToCustom,
                          itemBuilder: (_) => [
                            for (final p in AppPalette.presets)
                              PopupMenuItem(value: p.id, child: Text(p.name.tr)),
                          ],
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.content_copy_rounded,
                                  size: 18,
                                  color: Theme.of(context).colorScheme.primary),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text('Chép từ bảng có sẵn'.tr,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                        fontWeight: FontWeight.w600)),
                              ),
                            ]),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _LabeledSlider extends StatelessWidget {
  const _LabeledSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.display,
    required this.onChanged,
    this.onChangeEnd,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final String Function(double) display;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(width: 120, child: Text(label)),
        Expanded(
          child: Slider(
            value: value.clamp(min, max).toDouble(),
            min: min,
            max: max,
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ),
        SizedBox(
          width: 44,
          child: Text(display(value), textAlign: TextAlign.end),
        ),
      ],
    );
  }
}
/// Hình minh họa trực tiếp: thanh điều hướng giả đè lên nền nhiều màu, đổi theo
/// Blur, Độ mờ nền và Độ trong suốt đang chọn.
class _NavPreview extends StatelessWidget {
  const _NavPreview();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final g = GlassStyle.of(context);
    final bar = SizedBox(
      height: 52,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: ShapeDecoration(
                shape: const StadiumBorder(), color: scheme.primaryContainer),
            child: Row(children: [
              Icon(Icons.wb_sunny_outlined,
                  size: 20, color: scheme.onPrimaryContainer),
              const SizedBox(width: 6),
              Text('Tổng quan'.tr,
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: scheme.onPrimaryContainer)),
            ]),
          ),
          for (final i in [
            Icons.calendar_today_outlined,
            Icons.inventory_2_outlined,
            Icons.photo_library_outlined,
          ])
            Icon(i, color: scheme.onSurfaceVariant),
        ],
      ),
    );
    if (g.on) return _glass(context, bar);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 120,
        child: Stack(
          children: [
            // Nền nhiều màu để thấy rõ độ mờ.
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    scheme.primary,
                    scheme.tertiary,
                    scheme.secondary,
                    scheme.primaryContainer,
                  ]),
                ),
              ),
            ),
            for (var i = 0; i < 9; i++)
              Positioned(
                left: 12.0 + i * 38,
                top: 14.0 + (i.isEven ? 0 : 34),
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.85),
                    shape: i % 3 == 0 ? BoxShape.circle : BoxShape.rectangle,
                    borderRadius:
                        i % 3 == 0 ? null : BorderRadius.circular(6),
                  ),
                ),
              ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 8,
              child: GlassPill(child: bar),
            ),
          ],
        ),
      ),
    );
  }

  /// Kính: nền thật của app, một thẻ và thanh điều hướng đè lên chữ.
  Widget _glass(BuildContext context, Widget bar) => ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: AppBackdrop(
          child: SizedBox(
            height: 190,
            child: Stack(children: [
              Positioned(
                left: 18,
                right: 18,
                top: 16,
                height: 128,
                child: GlassPanel(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Chi phí'.tr,
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant)),
                        const SizedBox(height: 4),
                        const Text('12.5tr',
                            style: TextStyle(
                                fontSize: 28, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 14),
                        const Text('1.2tr   3.4tr   5.6tr   2.3tr',
                            maxLines: 1,
                            style: TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 14,
                child: GlassPill(child: bar),
              ),
            ]),
          ),
        ),
      );
}

/// Hình minh họa: máy tính bảng với cụm điều hướng dọc ở cạnh trái / phải.
class _RailPreview extends StatelessWidget {
  const _RailPreview({required this.onLeft});

  final bool onLeft;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rail = Container(
      width: 34,
      margin: const EdgeInsets.all(6),
      decoration: ShapeDecoration(
        shape: StadiumBorder(
            side: BorderSide(
                color: scheme.primary.withValues(alpha: 0.55), width: 1.3)),
        color: scheme.surfaceContainer,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Icon(Icons.wb_sunny_outlined, size: 16, color: scheme.primary),
          for (final i in [
            Icons.calendar_today_outlined,
            Icons.inventory_2_outlined,
            Icons.photo_library_outlined,
          ])
            Icon(i, size: 16, color: scheme.onSurfaceVariant),
        ],
      ),
    );
    final content = Expanded(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < 3; i++)
              Expanded(
                child: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return Center(
      child: Container(
        key: const ValueKey('rail-preview'),
        width: 240,
        height: 110,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant, width: 2),
          color: scheme.surface,
        ),
        child: Row(children: onLeft ? [rail, content] : [content, rail]),
      ),
    );
  }
}

/// Hình minh họa: điện thoại với thanh chức năng ở trên / dưới.
class _BarPosPreview extends StatelessWidget {
  const _BarPosPreview({required this.top});

  final bool top;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget pill(Color color, {double h = 18, bool border = false}) => Container(
          height: h,
          decoration: ShapeDecoration(
            shape: StadiumBorder(
                side: border
                    ? BorderSide(
                        color: scheme.primary.withValues(alpha: 0.55),
                        width: 1.3)
                    : BorderSide.none),
            color: color,
          ),
        );
    final functionBar = Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: pill(scheme.primaryContainer),
    );
    return Center(
      child: Container(
        key: const ValueKey('bar-preview'),
        width: 120,
        height: 170,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant, width: 2),
          color: scheme.surface,
        ),
        child: Column(
          children: [
            if (top) functionBar,
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < 3; i++)
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 5),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (!top) functionBar,
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: pill(scheme.surfaceContainer, h: 22, border: true),
            ),
          ],
        ),
      ),
    );
  }
}
class _ColorDialog extends StatefulWidget {
  const _ColorDialog({required this.initial});

  final Color initial;

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);

  @override
  Widget build(BuildContext context) {
    Widget row(String label, double v, double max, ValueChanged<double> f) =>
        Row(
          children: [
            SizedBox(width: 70, child: Text(label)),
            Expanded(child: Slider(value: v.clamp(0, max), max: max, onChanged: f)),
          ],
        );
    return AlertDialog(
      title: Text('Màu tùy chỉnh'.tr),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 48,
              decoration: BoxDecoration(
                color: _hsv.toColor(),
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            row('Sắc độ'.tr, _hsv.hue, 360,
                (v) => setState(() => _hsv = _hsv.withHue(v))),
            row('Đậm nhạt'.tr, _hsv.saturation, 1,
                (v) => setState(() => _hsv = _hsv.withSaturation(v))),
            row('Độ sáng'.tr, _hsv.value, 1,
                (v) => setState(() => _hsv = _hsv.withValue(v))),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Hủy'.tr)),
        FilledButton(
            onPressed: () => Navigator.pop(context, _hsv.toColor()),
            child: Text('Áp dụng'.tr)),
      ],
    );
  }
}
