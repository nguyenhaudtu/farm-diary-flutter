import 'dart:convert';

import 'package:flutter/foundation.dart' show immutable;
import 'package:material_ui/material_ui.dart' show IconData, Icons;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/vn_text.dart';
import '../../core/i18n/i18n.dart';
import '../db_providers.dart';
import 'app_settings.dart';

/// 3 tab của màn Cài đặt.
enum SettingsTab {
  app('Ứng dụng', Icons.tune_rounded),
  connect('Kết nối', Icons.cloud_sync_outlined),
  garden('Vườn', Icons.park_outlined);

  const SettingsTab(this._label, this.icon);
  final String _label;
  String get label => _label.tr;
  final IconData icon;
}

/// Một mục cài đặt (thẻ trên điện thoại / dòng danh mục trên màn rộng).
class SettingsEntry {
  const SettingsEntry(this.id, this.tab, this._title, this.icon, this.keywords);

  final String id;
  final SettingsTab tab;
  final String _title;
  String get title => _title.tr;
  final IconData icon;

  /// Từ khóa để tìm kiếm (không dấu, không phân biệt hoa thường).
  final String keywords;
}

/// Danh mục mục cài đặt (thứ tự mặc định).
const settingsEntries = <SettingsEntry>[
  SettingsEntry('appearance', SettingsTab.app, 'Giao diện', Icons.palette_outlined,
      'sáng tối hệ thống màu chủ đạo theme'),
  SettingsEntry('navBar', SettingsTab.app, 'Điều hướng',
      Icons.view_carousel_outlined,
      'thanh điều hướng 4 tab ẩn khi cuộn blur làm mờ độ mờ trong suốt thanh tìm kiếm kính tốc độ hiệu ứng chuyển trang'),
  SettingsEntry('navigation', SettingsTab.app, 'Cử chỉ', Icons.swipe_outlined,
      'thanh chức năng thanh tab trái phải trên dưới vuốt chuyển trang vuốt ô ca ẩn thanh lọc khi cuộn một tay'),
  SettingsEntry('dayRemind', SettingsTab.app, 'Nhắc ca làm hằng ngày',
      Icons.notifications_active_outlined,
      'thông báo nhắc 22:00 giờ nhắc gửi thử xem ca hôm nay'),
  SettingsEntry('format', SettingsTab.app, 'Định dạng', Icons.text_format_rounded,
      'ngày tháng tiền tệ dấu chấm nghìn rút gọn'),
  SettingsEntry('demo', SettingsTab.app, 'Dữ liệu mẫu', Icons.dataset_outlined,
      'nạp dữ liệu mẫu thử demo'),
  SettingsEntry('donate', SettingsTab.app, 'Ủng hộ tác giả',
      Icons.volunteer_activism_outlined, 'ủng hộ donate mã qr chuyển khoản cà phê'),
  SettingsEntry('guide', SettingsTab.connect, 'Hướng dẫn kết nối',
      Icons.menu_book_outlined,
      'hướng dẫn người mới bắt đầu kết nối google sheets apps script từng bước'),
  SettingsEntry('sheets', SettingsTab.connect, 'Google Sheets / Apps Script',
      Icons.sync_alt_rounded,
      'đồng bộ url web app mã khóa key code12 tải lại toàn bộ drive'),
  SettingsEntry('devices', SettingsTab.connect, 'Các máy đã kết nối',
      Icons.devices_rounded,
      'danh sách máy thiết bị đăng nhập điện thoại máy tính bảng xóa dữ liệu máy từ xa đổi tên máy'),
  SettingsEntry('weather', SettingsTab.connect, 'Thời tiết', Icons.wb_sunny_outlined,
      'open-meteo mưa nắng uv dự báo nhiệt độ tọa độ'),
  SettingsEntry('images', SettingsTab.connect, 'Hình ảnh & bộ nhớ đệm',
      Icons.photo_library_outlined,
      'nhãn ảnh lưu về máy xem online tải ảnh drive cache dung lượng xóa bộ nhớ đệm'),
  SettingsEntry('backup', SettingsTab.connect, 'Sao lưu & phục hồi',
      Icons.backup_outlined, 'xuất nhập json sao lưu khôi phục dữ liệu'),
  SettingsEntry('update', SettingsTab.connect, 'Cập nhật ứng dụng',
      Icons.system_update_alt_rounded, 'ota phiên bản bản mới tải cài đặt apk'),
  SettingsEntry('plots', SettingsTab.garden, 'Lô / khu vực', Icons.grid_view_rounded,
      'lô tên diện tích ha số cây ghi chú khu vực'),
  SettingsEntry('location', SettingsTab.garden, 'Vị trí vườn',
      Icons.place_outlined, 'gps vĩ độ kinh độ tọa độ thời tiết nắng mưa google maps bản đồ'),
  SettingsEntry('trees', SettingsTab.garden, 'Số cây theo tuổi',
      Icons.forest_outlined, 'cây kinh doanh cây tơ năm trồng tuổi bình quân'),
  SettingsEntry('cycles', SettingsTab.garden, 'Chu kỳ ra hoa & tuổi trái',
      Icons.local_florist_outlined,
      'làm bông xổ nhụy thu hoạch dự kiến 105 120 ngày'),
  SettingsEntry('water', SettingsTab.garden, 'Nhắc tưới', Icons.water_drop_outlined,
      'chu kỳ ngày tưới giai đoạn sinh trưởng'),
  SettingsEntry('seasons', SettingsTab.garden, 'Vụ mùa', Icons.event_note_outlined,
      'vụ bắt đầu kết thúc tạo vụ mới'),
  SettingsEntry('workTypes', SettingsTab.garden, 'Loại công việc', Icons.checklist_rounded,
      'thêm loại công việc sửa tên xóa ẩn hiện danh sách việc ca làm'),
  SettingsEntry('pesticideGroups', SettingsTab.garden, 'Nhóm phân thuốc',
      Icons.science_outlined,
      'nhóm phân loại phân thuốc thuốc bvtv phân bón thêm sửa xóa loại phân thuốc'),
  SettingsEntry('supplyGroups', SettingsTab.garden, 'Nhóm vật tư',
      Icons.handyman_outlined,
      'nhóm phân loại vật tư thêm sửa xóa loại vật tư'),
  SettingsEntry('handbook', SettingsTab.garden, 'Cẩm nang', Icons.menu_book_outlined,
      'cẩm nang hướng dẫn chăm sóc giai đoạn việc cần làm thanh công cụ'),
  SettingsEntry('recipes', SettingsTab.garden, 'Công thức', Icons.science_outlined,
      'công thức pha phân thuốc liều lượng nước thanh công cụ'),
  SettingsEntry('csv', SettingsTab.garden, 'Xuất dữ liệu',
      Icons.table_chart_outlined,
      'excel xlsx markdown md pdf ảnh gemini ai phân tích xuất thống kê bảng số liệu chia sẻ'),
];

/// Ẩn / hiện và thứ tự các mục của từng tab (lưu cục bộ theo từng máy).
@immutable
class SettingsLayout {
  const SettingsLayout({this.hidden = const {}, this.order = const {}});

  final Set<String> hidden;

  /// Thứ tự mục theo tab (mã tab → danh sách id); mục chưa có đứng cuối.
  final Map<String, List<String>> order;

  /// Các mục của [tab] theo thứ tự đã chọn. [includeHidden] cho màn tùy chỉnh.
  List<SettingsEntry> arrange(SettingsTab tab,
      {List<SettingsEntry> all = settingsEntries, bool includeHidden = false}) {
    final mine = [for (final e in all) if (e.tab == tab) e];
    final pos = {
      for (final (i, id) in (order[tab.name] ?? const <String>[]).indexed) id: i,
    };
    final sorted = [...mine]..sort((a, b) {
        final pa = pos[a.id] ?? 1000 + mine.indexOf(a);
        final pb = pos[b.id] ?? 1000 + mine.indexOf(b);
        return pa.compareTo(pb);
      });
    return [
      for (final e in sorted)
        if (includeHidden || !hidden.contains(e.id)) e,
    ];
  }

  SettingsLayout toggled(String id) => SettingsLayout(
        hidden: hidden.contains(id) ? ({...hidden}..remove(id)) : {...hidden, id},
        order: order,
      );

  /// Đưa mục ở vị trí [from] tới vị trí [to] (đã trừ mục bị nhấc, như onReorderItem).
  SettingsLayout moved(SettingsTab tab, int from, int to,
      {List<SettingsEntry> all = settingsEntries}) {
    final ids = [for (final e in arrange(tab, all: all, includeHidden: true)) e.id];
    if (from < 0 || from >= ids.length) return this;
    final id = ids.removeAt(from);
    final dest = to.clamp(0, ids.length);
    ids.insert(dest, id);
    return SettingsLayout(hidden: hidden, order: {...order, tab.name: ids});
  }

  /// Kéo giữ trên danh sách đang hiển thị (đã bỏ mục ẩn): đưa mục [from]
  /// tới vị trí [to] (như onReorderItem), giữ nguyên vị trí các mục ẩn.
  SettingsLayout reorderVisible(SettingsTab tab, int from, int to,
      {List<SettingsEntry> all = settingsEntries}) {
    final shown = arrange(tab, all: all);
    final full = [for (final e in arrange(tab, all: all, includeHidden: true)) e.id];
    if (from < 0 || from >= shown.length) return this;
    final id = shown[from].id;
    final rest = [for (final e in shown) if (e.id != id) e.id];
    full.remove(id);
    final at = rest.isEmpty
        ? 0
        : (to < rest.length
            ? full.indexOf(rest[to])
            : full.indexOf(rest.last) + 1);
    full.insert(at, id);
    return SettingsLayout(hidden: hidden, order: {...order, tab.name: full});
  }

  Map<String, Object?> toJson() => {
        'hidden': hidden.toList(),
        'order': order,
      };

  factory SettingsLayout.fromJson(Object? raw) {
    try {
      final m = raw is String ? jsonDecode(raw) : raw;
      if (m is! Map) return const SettingsLayout();
      return SettingsLayout(
        hidden: {for (final e in (m['hidden'] as List? ?? const [])) '$e'},
        order: {
          for (final e in (m['order'] as Map? ?? const {}).entries)
            '${e.key}': [for (final i in (e.value as List)) '$i'],
        },
      );
    } catch (_) {
      return const SettingsLayout();
    }
  }
}

/// Tìm kiếm không phân biệt dấu / hoa thường: mọi từ trong ô tìm phải xuất
/// hiện trong tên hoặc từ khóa của mục.
abstract final class SettingsSearch {
  static List<SettingsEntry> filter(
      List<SettingsEntry> entries, String query) {
    final words = VnText.fold(query)
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return entries;
    return [
      for (final e in entries)
        if (_matches(e, words)) e,
    ];
  }

  static bool _matches(SettingsEntry e, List<String> words) {
    final hay = VnText.fold('${e._title} ${e.title} ${e.keywords} ${e.tab.label}');
    return words.every(hay.contains);
  }
}

class SettingsLayoutController extends Notifier<SettingsLayout> {
  static const key = 'ui.settings.layout';

  @override
  SettingsLayout build() => SettingsLayout.fromJson(
      ref.watch(sharedPreferencesProvider).getString(key));

  void _save(SettingsLayout l) {
    state = l;
    final json = jsonEncode(l.toJson());
    ref.read(sharedPreferencesProvider).setString(key, json);
    ref.read(settingsRepositoryProvider).set(key, json).catchError((Object _) {});
  }

  void toggle(String id) => _save(state.toggled(id));
  void move(SettingsTab tab, int from, int to) =>
      _save(state.moved(tab, from, to));
  void reorderVisible(SettingsTab tab, int from, int to) =>
      _save(state.reorderVisible(tab, from, to));
  void reset() => _save(const SettingsLayout());
}

final settingsLayoutProvider =
    NotifierProvider<SettingsLayoutController, SettingsLayout>(
        SettingsLayoutController.new);