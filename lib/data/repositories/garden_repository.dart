import 'package:drift/drift.dart';

import '../../domain/models/stock_item.dart';
import '../../domain/services/plot_rows.dart';
import '../local/app_database.dart';
import '../local/id_gen.dart';
import 'settings_repository.dart';
import 'db_writes.dart';

class GardenException implements Exception {
  GardenException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Cài đặt vườn: lô, cây theo năm trồng, chu kỳ ra hoa, vụ mùa, vị trí,
/// nhắc tưới. Mọi thao tác lưu ghi trong MỘT giao dịch (trừ các khóa `garden.*`
/// của bảng settings).
class GardenRepository {
  GardenRepository(this.db, this.writes, {String Function()? newId})
      : _newId = newId ?? IdGen.next,
        _settings = SettingsRepository(db);

  final AppDatabase db;
  final DbWrites writes;
  final String Function() _newId;
  final SettingsRepository _settings;

  static const kLat = 'garden.lat';
  static const kLng = 'garden.lng';
  static const kPlace = 'garden.place';
  static const kMatureAge = 'garden.matureAge';
  static const kWaterDays = 'garden.waterDays.';
  static const kWaterMinutes = 'garden.waterMin.';

  /// Giai đoạn tự chọn để tính lịch tưới (không có = tự động).
  static const kWaterStage = 'garden.waterStage';

  /// Dòng nhắc tưới ở Ca dự kiến, trang Ca làm (mặc định bật).
  static const kWaterRemind = 'garden.waterRemind';

  /// Nhóm tự thêm của từng loại hàng (khóa pp.itemGroups. + mã loại).
  static String kGroups(StockKind k) => 'app.itemGroups.${k.code}';

  /// Nhóm có nghĩa với bộ lọc vật tư theo loại việc → không đổi tên / xóa.
  static const systemGroups = {'Phân bón gốc', 'Thuốc BVTV', 'Phân bón lá'};

  String _name(String s, String what) {
    final t = s.trim();
    if (t.isEmpty) throw GardenException('Nhập $what.');
    return t;
  }

  // ----------------------------------------------------------------- Lô

  Future<String> savePlot({
    String? id,
    required String name,
    double? areaHa,
    int? treeCount,
    String? note,
    List<PlotRowSpec> rows = const [],
  }) async {
    final n = _name(name, 'tên lô');
    if (rows.length > PlotRows.maxRows) {
      throw GardenException('Tối đa ${PlotRows.maxRows} hàng.');
    }
    if (rows.any((r) => r.count <= 0 || r.count > PlotRows.maxPerRow)) {
      throw GardenException('Số cây mỗi hàng từ 1 đến ${PlotRows.maxPerRow}.');
    }
    final thisYear = DateTime.now().year;
    if (rows.any((r) =>
        r.year != null && (r.year! < 1990 || r.year! > thisYear + 1))) {
      throw GardenException('Năm trồng chưa hợp lý.');
    }
    // Có sơ đồ hàng → số cây của lô là tổng các hàng.
    if (rows.isNotEmpty) treeCount = PlotRows.total(rows);
    if (areaHa != null && areaHa < 0) throw GardenException('Diện tích không âm.');
    if (treeCount != null && treeCount < 0) throw GardenException('Số cây không âm.');
    final pid = id ?? 'pl_${_newId()}';
    return writes.run((w) async {
      await w.upsert(
        db.plots,
        pid,
        PlotsCompanion(
          id: Value(pid),
          name: Value(n),
          areaHa: Value(areaHa),
          treeCount: Value(treeCount),
          note: Value(_blank(note)),
          treeRows: Value(PlotRows.encode(rows)),
          updatedAt: Value(DateTime.now()),
          syncedAt: const Value(null),
          deleted: const Value(false),
        ),
      );
      return pid;
    });
  }

  Future<void> deletePlot(String id) => writes.run((w) async {
        await w.delete(db.plots, id);
        final groups = await (db.select(db.plotTreeGroups)
              ..where((g) => g.plotId.equals(id) & g.deleted.equals(false)))
            .get();
        for (final g in groups) {
          await w.delete(db.plotTreeGroups, g.id);
        }
      });

  // ---------------------------------------------------- Cây theo năm trồng

  Future<String> saveTreeGroup({
    String? id,
    required String plotId,
    required int plantedYear,
    required int treeCount,
    String? variety,
  }) async {
    if (plantedYear < 1990 || plantedYear > DateTime.now().year + 1) {
      throw GardenException('Năm trồng chưa hợp lý.');
    }
    if (treeCount <= 0) throw GardenException('Nhập số cây lớn hơn 0.');
    final gid = id ?? 'tg_${_newId()}';
    return writes.run((w) async {
      await w.upsert(
        db.plotTreeGroups,
        gid,
        PlotTreeGroupsCompanion(
          id: Value(gid),
          plotId: Value(plotId),
          plantedYear: Value(plantedYear),
          treeCount: Value(treeCount),
          variety: Value(_blank(variety)),
          updatedAt: Value(DateTime.now()),
          deleted: const Value(false),
        ),
      );
      return gid;
    });
  }

  Future<void> deleteTreeGroup(String id) =>
      writes.run((w) => w.delete(db.plotTreeGroups, id));

  // ------------------------------------------------------------- Vụ mùa

  Future<String> saveSeason({
    String? id,
    required String name,
    DateTime? start,
    DateTime? end,
    String? note,
  }) async {
    final n = _name(name, 'tên vụ');
    if (start != null && end != null && end.isBefore(start)) {
      throw GardenException('Ngày kết thúc phải sau ngày bắt đầu.');
    }
    final sid = id ?? 'se_${_newId()}';
    return writes.run((w) async {
      await w.upsert(
        db.seasons,
        sid,
        SeasonsCompanion(
          id: Value(sid),
          name: Value(n),
          startDate: Value(start),
          endDate: Value(end),
          note: Value(_blank(note)),
          updatedAt: Value(DateTime.now()),
          syncedAt: const Value(null),
          deleted: const Value(false),
        ),
      );
      return sid;
    });
  }

  Future<void> deleteSeason(String id) =>
      writes.run((w) => w.delete(db.seasons, id));

  // ------------------------------------------------- Chu kỳ ra hoa

  Future<String> saveCycle({
    String? id,
    required String plotId,
    String? seasonId,
    DateTime? bloomStart,
    DateTime? pollination,
    String? note,
  }) async {
    if (bloomStart != null &&
        pollination != null &&
        pollination.isBefore(bloomStart)) {
      throw GardenException('Ngày xổ nhụy phải sau ngày làm bông.');
    }
    final cid = id ?? 'cy_${_newId()}';
    return writes.run((w) async {
      await w.upsert(
        db.cycles,
        cid,
        CyclesCompanion(
          id: Value(cid),
          plotId: Value(plotId),
          seasonId: Value(seasonId),
          bloomStartDate: Value(bloomStart),
          pollinationDate: Value(pollination),
          note: Value(_blank(note)),
          updatedAt: Value(DateTime.now()),
          syncedAt: const Value(null),
          deleted: const Value(false),
        ),
      );
      return cid;
    });
  }

  Future<void> deleteCycle(String id) =>
      writes.run((w) => w.delete(db.cycles, id));

  // ------------------------------------------- Vị trí, nhắc tưới, tuổi cây

  /// Vĩ độ [-90, 90], kinh độ [-180, 180]. Cả hai null → xóa vị trí.
  Future<void> setLocation({double? lat, double? lng, String? place}) async {
    if ((lat == null) != (lng == null)) {
      throw GardenException('Nhập đủ cả vĩ độ và kinh độ.');
    }
    if (lat != null && (lat < -90 || lat > 90)) {
      throw GardenException('Vĩ độ phải từ -90 đến 90.');
    }
    if (lng != null && (lng < -180 || lng > 180)) {
      throw GardenException('Kinh độ phải từ -180 đến 180.');
    }
    await _settings.set(kLat, lat);
    await _settings.set(kLng, lng);
    await _settings.set(kPlace, _blank(place));
  }

  /// Chu kỳ tưới (ngày) theo giai đoạn; null = dùng mặc định.
  Future<void> setWaterDays(String stageCode, int? days) async {
    if (days != null && (days < 1 || days > 30)) {
      throw GardenException('Chu kỳ tưới từ 1 đến 30 ngày.');
    }
    return _settings.set('$kWaterDays$stageCode', days);
  }

  /// Số phút tưới theo giai đoạn; null = theo ca tưới gần nhất.
  Future<void> setWaterMinutes(String stageCode, int? minutes) async {
    if (minutes != null && (minutes < 1 || minutes > 600)) {
      throw GardenException('Số phút tưới từ 1 đến 600.');
    }
    return _settings.set('$kWaterMinutes$stageCode', minutes);
  }

  Future<void> setWaterStage(String? stageCode) =>
      _settings.set(kWaterStage, stageCode);

  Future<void> setWaterRemind(bool on) => _settings.set(kWaterRemind, on);

  Future<void> setMatureAge(int years) async {
    if (years < 1 || years > 10) throw GardenException('Tuổi từ 1 đến 10 năm.');
    return _settings.set(kMatureAge, years);
  }

  // ------------------------------------------- Nhóm phân thuốc / vật tư

  Future<List<String>> customGroups(StockKind k) async =>
      [for (final g in await _settings.get<List<dynamic>>(kGroups(k)) ?? const []) '$g'];

  Future<void> addItemGroup(StockKind k, String name) async {
    final n = _name(name, 'tên nhóm');
    final cur = await customGroups(k);
    if (cur.any((g) => g.toLowerCase() == n.toLowerCase()) ||
        systemGroups.any((g) => g.toLowerCase() == n.toLowerCase())) {
      throw GardenException('Nhóm "$n" đã có.');
    }
    await _settings.set(kGroups(k), [...cur, n]);
  }

  /// Đổi tên nhóm: mọi mặt hàng cùng loại trong nhóm đó đổi theo.
  Future<int> renameItemGroup(StockKind k, String from, String to) async {
    final n = _name(to, 'tên nhóm');
    if (systemGroups.contains(from)) {
      throw GardenException('Nhóm "$from" dùng để lọc theo loại việc nên không đổi tên.');
    }
    final cur = await customGroups(k);
    if (n != from &&
        (cur.any((g) => g.toLowerCase() == n.toLowerCase()) ||
            systemGroups.any((g) => g.toLowerCase() == n.toLowerCase()))) {
      throw GardenException('Nhóm "$n" đã có.');
    }
    final changed = await writes.run((w) async {
      final rows = await (db.select(db.items)
            ..where((i) =>
                i.deleted.equals(false) &
                i.kind.equalsValue(k) &
                i.groupName.equals(from)))
          .get();
      for (final r in rows) {
        await w.patch(db.items, r.id,
            ItemsCompanion(groupName: Value(n), updatedAt: Value(DateTime.now())));
      }
      return rows.length;
    });
    await _settings.set(kGroups(k), [
      for (final g in cur) g == from ? n : g,
      if (!cur.contains(from) && changed == 0) n,
    ]);
    return changed;
  }

  /// Xóa nhóm: mặt hàng trong nhóm chuyển về "Khác" (không xóa mặt hàng).
  Future<int> deleteItemGroup(StockKind k, String group) async {
    if (systemGroups.contains(group)) {
      throw GardenException('Nhóm "$group" dùng để lọc theo loại việc nên không xóa.');
    }
    final changed = await writes.run((w) async {
      final rows = await (db.select(db.items)
            ..where((i) =>
                i.deleted.equals(false) &
                i.kind.equalsValue(k) &
                i.groupName.equals(group)))
          .get();
      for (final r in rows) {
        await w.patch(db.items, r.id,
            ItemsCompanion(groupName: const Value(null), updatedAt: Value(DateTime.now())));
      }
      return rows.length;
    });
    final cur = await customGroups(k);
    await _settings.set(kGroups(k), [for (final g in cur) if (g != group) g]);
    return changed;
  }

  static String? _blank(String? s) {
    final t = s?.trim();
    return t == null || t.isEmpty ? null : t;
  }
}