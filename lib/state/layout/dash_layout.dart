import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db_providers.dart';
import '../settings/app_settings.dart';

/// Cấu hình một ô thông tin: kích thước theo ô lưới (rộng × cao) và ẩn/hiện.
@immutable
class TileConf {
  const TileConf(this.id, this.w, this.h,
      {this.hidden = false, this.pos = const {}});

  final String id;
  final int w;
  final int h;
  final bool hidden;

  /// Vị trí (cột, hàng) ở chế độ xếp tự do, lưu riêng theo số cột của lưới
  /// (điện thoại 2, tablet 4, màn rộng 6).
  final Map<int, (int, int)> pos;

  TileConf copyWith({int? w, int? h, bool? hidden, Map<int, (int, int)>? pos}) =>
      TileConf(id, w ?? this.w, h ?? this.h,
          hidden: hidden ?? this.hidden, pos: pos ?? this.pos);

  Map<String, Object> toJson() => {
        'id': id,
        'w': w,
        'h': h,
        if (hidden) 'hidden': true,
        if (pos.isNotEmpty)
          'pos': {
            for (final e in pos.entries) '${e.key}': [e.value.$1, e.value.$2],
          },
      };

  static TileConf? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], w = j['w'], h = j['h'];
    if (id is! String || w is! int || h is! int) return null;
    final pos = <int, (int, int)>{};
    final raw = j['pos'];
    if (raw is Map) {
      for (final e in raw.entries) {
        final k = int.tryParse('${e.key}');
        final v = e.value;
        if (k != null && v is List && v.length == 2 && v[0] is int && v[1] is int) {
          pos[k] = (v[0] as int, v[1] as int);
        }
      }
    }
    return TileConf(id, w, h, hidden: j['hidden'] == true, pos: pos);
  }

  @override
  bool operator ==(Object other) =>
      other is TileConf &&
      other.id == id &&
      other.w == w &&
      other.h == h &&
      other.hidden == hidden &&
      mapEquals(other.pos, pos);

  @override
  int get hashCode => Object.hash(id, w, h, hidden, Object.hashAll(pos.entries.map((e) => Object.hash(e.key, e.value))));
}

/// Một trang có lưới ô chỉnh được: khóa lưu + bố cục mặc định.
/// So sánh theo [key] (dùng làm tham số provider).
@immutable
class DashPageSpec {
  const DashPageSpec(this.key, this.defaults);

  /// vd 'today' → lưu ở khóa `ui.layout.today`.
  final String key;
  final List<TileConf> defaults;

  String get storageKey => 'ui.layout.$key';

  @override
  bool operator ==(Object other) => other is DashPageSpec && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// Bố cục ô của một trang (thứ tự = thứ tự xếp). Đọc đồng bộ từ
/// SharedPreferences (mở app không nháy bố cục mặc định), ghi kèm bảng
/// `settings` (khóa `ui.*` chỉ lưu trên máy, không đẩy Sheets).
class DashLayoutController extends Notifier<List<TileConf>> {
  DashLayoutController(this.page);

  final DashPageSpec page;

  @override
  List<TileConf> build() {
    final raw = ref.watch(sharedPreferencesProvider).getString(page.storageKey);
    return merge(page.defaults, _decode(raw));
  }

  static List<TileConf>? _decode(String? raw) {
    if (raw == null) return null;
    try {
      final list = jsonDecode(raw);
      if (list is! List) return null;
      return [
        for (final j in list)
          if (TileConf.fromJson(j) case final t?) t,
      ];
    } on FormatException {
      return null;
    }
  }

  /// Giữ thứ tự/kích thước đã lưu; bỏ ô không còn tồn tại; ô mới (bản cập
  /// nhật thêm vào) nối cuối theo mặc định.
  @visibleForTesting
  static List<TileConf> merge(List<TileConf> defaults, List<TileConf>? saved) {
    if (saved == null) return defaults;
    final known = {for (final d in defaults) d.id};
    final out = <TileConf>[];
    final seen = <String>{};
    for (final s in saved) {
      if (known.contains(s.id) && seen.add(s.id)) out.add(s);
    }
    for (final d in defaults) {
      if (!seen.contains(d.id)) out.add(d);
    }
    return out;
  }

  void save(List<TileConf> tiles) {
    if (listEquals(tiles, state)) return;
    state = List.unmodifiable(tiles);
    final json = [for (final t in tiles) t.toJson()];
    ref.read(sharedPreferencesProvider).setString(page.storageKey, jsonEncode(json));
    ref
        .read(settingsRepositoryProvider)
        .set(page.storageKey, json)
        .catchError((Object _) {});
  }

  void reset() {
    state = page.defaults;
    ref.read(sharedPreferencesProvider).remove(page.storageKey);
    ref
        .read(settingsRepositoryProvider)
        .set(page.storageKey, null)
        .catchError((Object _) {});
  }
}

final dashLayoutProvider =
    NotifierProvider.family<DashLayoutController, List<TileConf>, DashPageSpec>(
  DashLayoutController.new,
);

/// Trang đang ở chế độ chỉnh bố cục (khóa trang) — khi đó tắt vuốt ngang
/// chuyển trang để kéo thả/kéo góc không bị nhầm.
class LayoutEditing extends Notifier<String?> {
  @override
  String? build() => null;

  void start(String key) => state = key;
  void stop() => state = null;
}

final layoutEditingProvider =
    NotifierProvider<LayoutEditing, String?>(LayoutEditing.new);
