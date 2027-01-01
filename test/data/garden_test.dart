import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/garden_repository.dart';
import 'package:farm_diary/data/repositories/settings_repository.dart';
import 'package:farm_diary/data/repositories/stock_repository.dart';
import 'package:farm_diary/data/repositories/db_writes.dart';
import 'package:farm_diary/domain/models/stock_item.dart';
import 'package:farm_diary/domain/services/plot_rows.dart';
import 'package:farm_diary/data/sync/sync_codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late DbWrites writes;
  late GardenRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    writes = DbWrites(db);
    repo = GardenRepository(db, writes);
  });
  tearDown(() => db.close());

  test('lô: thêm, sửa, xóa mềm — mỗi lần là một bước Hoàn tác, vào outbox', () async {
    final id = await repo.savePlot(name: '  Lô A ', areaHa: 1.5, treeCount: 100);
    final p = await db.select(db.plots).getSingle();
    expect(p.name, 'Lô A');
    expect(p.areaHa, 1.5);
    expect((await db.select(db.outbox).get()).single.rowId, id);

    await repo.savePlot(id: id, name: 'Lô A1', treeCount: 90);
    expect((await db.select(db.plots).getSingle()).name, 'Lô A1');

    await repo.deletePlot(id);
    expect((await db.select(db.plots).getSingle()).deleted, isTrue);
  });

  test('lô theo sơ đồ hàng: số cây = tổng hàng; đồng bộ cột treeRows', () async {
    final id = await repo.savePlot(
        name: 'Lô B',
        treeCount: 5,
        rows: [...PlotRows.grid(3, 20, 2019), const PlotRowSpec(10)]);
    final p = await db.select(db.plots).getSingle();
    expect(p.treeCount, 70);
    expect(PlotRows.decode(p.treeRows).length, 4);

    final codec = SyncCodec(db);
    final out = (await codec.read('plots', id))!;
    expect(out['treeRows'], [
      {'n': 20, 'y': 2019},
      {'n': 20, 'y': 2019},
      {'n': 20, 'y': 2019},
      {'n': 10},
    ]);
    // Máy khác bỏ sơ đồ hàng (Sheet trả về []) → null trên máy này.
    out['treeRows'] = <Object>[];
    out['updatedAt'] = (out['updatedAt'] as int) + 1000;
    expect(await codec.apply('plots', out), isTrue);
    expect((await db.select(db.plots).getSingle()).treeRows, isNull);

    // Bỏ sơ đồ hàng → số cây nhập tay.
    await repo.savePlot(id: id, name: 'Lô B', treeCount: 50);
    expect((await db.select(db.plots).getSingle()).treeCount, 50);
    await expectLater(
        repo.savePlot(name: 'C', rows: [const PlotRowSpec(5, 1800)]),
        throwsA(isA<GardenException>()));
  });

  test('kiểm tra dữ liệu: tên trống, số âm, vụ ngược ngày, chu kỳ ngược ngày', () async {
    await expectLater(repo.savePlot(name: ' '), throwsA(isA<GardenException>()));
    await expectLater(repo.savePlot(name: 'A', treeCount: -1), throwsA(isA<GardenException>()));
    await expectLater(
        repo.saveSeason(name: 'V', start: DateTime(2026, 5), end: DateTime(2026, 1)),
        throwsA(isA<GardenException>()));
    await expectLater(
        repo.saveCycle(
            plotId: 'p', bloomStart: DateTime(2026, 3, 10), pollination: DateTime(2026, 3, 1)),
        throwsA(isA<GardenException>()));
    await expectLater(repo.saveTreeGroup(plotId: 'p', plantedYear: 1900, treeCount: 5),
        throwsA(isA<GardenException>()));
    await expectLater(repo.saveTreeGroup(plotId: 'p', plantedYear: 2020, treeCount: 0),
        throwsA(isA<GardenException>()));
  });

  test('xóa lô cũng xóa các nhóm cây của lô', () async {
    final id = await repo.savePlot(name: 'A');
    await repo.saveTreeGroup(plotId: id, plantedYear: 2020, treeCount: 10);
    await repo.deletePlot(id);
    final g = await db.select(db.plotTreeGroups).getSingle();
    expect(g.deleted, isTrue);
  });

  test('vụ và chu kỳ ra hoa', () async {
    final pid = await repo.savePlot(name: 'A');
    final sid = await repo.saveSeason(
        name: 'Vụ 2026', start: DateTime(2026, 1, 1), end: null);
    final cid = await repo.saveCycle(
        plotId: pid,
        seasonId: sid,
        bloomStart: DateTime(2026, 3, 1),
        pollination: DateTime(2026, 3, 20));
    final c = await db.select(db.cycles).getSingle();
    expect(c.id, cid);
    expect(c.pollinationDate, DateTime(2026, 3, 20));
    expect(c.seasonId, sid);
    final tables = (await db.select(db.outbox).get()).map((o) => o.targetTable).toSet();
    expect(tables, {'plots', 'seasons', 'cycles'});
  });

  test('vị trí, nhắc tưới, tuổi cây: khóa garden.*', () async {
    final s = SettingsRepository(db);
    await repo.setLocation(lat: 12.667, lng: 108.05, place: 'Buôn Ma Thuột');
    expect(await s.get<num>('garden.lat'), 12.667);
    expect(await s.get<String>('garden.place'), 'Buôn Ma Thuột');
    await expectLater(repo.setLocation(lat: 12.6, lng: null), throwsA(isA<GardenException>()));
    await expectLater(repo.setLocation(lat: 120, lng: 10), throwsA(isA<GardenException>()));

    await repo.setWaterDays('nuoi_trai', 4);
    expect(await s.get<num>('garden.waterDays.nuoi_trai'), 4);
    await repo.setWaterDays('nuoi_trai', null);
    expect(await s.get<num>('garden.waterDays.nuoi_trai'), isNull);
    await expectLater(repo.setWaterDays('x', 99), throwsA(isA<GardenException>()));
    await repo.setWaterMinutes('nuoi_trai', 40);
    await repo.setWaterStage('nuoi_trai');
    await repo.setWaterRemind(false);
    expect(await s.watchPrefix('garden.water').first, {
      'garden.waterMin.nuoi_trai': 40,
      'garden.waterStage': 'nuoi_trai',
      'garden.waterRemind': false,
    });
    await expectLater(repo.setWaterMinutes('x', 0), throwsA(isA<GardenException>()));

    await repo.setMatureAge(4);
    expect(await s.get<num>('garden.matureAge'), 4);
    // Khóa garden.* được đồng bộ (không phải ui./sys.).
    final queued = (await db.select(db.outbox).get()).map((o) => o.rowId);
    expect(queued, contains('garden.lat'));
  });

  group('Nhóm phân thuốc / vật tư', () {
    late StockRepository stock;
    setUp(() => stock = StockRepository(db, writes));

    Future<String> item(String name, StockKind k, String? group) =>
        stock.createItem(kind: k, name: name, unit: 'chai', groupName: group);

    Future<List<String?>> groupsOf(StockKind k) async => [
          for (final r in await (db.select(db.items)
                ..where((i) => i.kind.equalsValue(k))
                ..orderBy([(i) => OrderingTerm.asc(i.name)]))
              .get())
            r.groupName,
        ];

    test('thêm nhóm tự thêm; chặn trùng (kể cả nhóm hệ thống)', () async {
      await repo.addItemGroup(StockKind.supply, 'Dụng cụ');
      expect(await repo.customGroups(StockKind.supply), ['Dụng cụ']);
      await expectLater(repo.addItemGroup(StockKind.supply, 'dụng cụ'),
          throwsA(isA<GardenException>()));
      await expectLater(repo.addItemGroup(StockKind.pesticide, 'thuốc bvtv'),
          throwsA(isA<GardenException>()));
      // Nhóm của loại khác không lẫn.
      expect(await repo.customGroups(StockKind.pesticide), isEmpty);
    });

    test('đổi tên: mọi mặt hàng cùng loại trong nhóm đổi theo, 1 bước Hoàn tác',
        () async {
      await item('A', StockKind.pesticide, 'Nhóm cũ');
      await item('B', StockKind.pesticide, 'Nhóm cũ');
      await item('C', StockKind.supply, 'Nhóm cũ'); // loại khác: giữ nguyên
      await item('D', StockKind.pesticide, 'Khác nữa');
      await db.delete(db.outbox).go();

      final n = await repo.renameItemGroup(StockKind.pesticide, 'Nhóm cũ', 'Nhóm mới');
      expect(n, 2);
      expect(await groupsOf(StockKind.pesticide), ['Nhóm mới', 'Nhóm mới', 'Khác nữa']);
      expect(await groupsOf(StockKind.supply), ['Nhóm cũ']);
      expect((await db.select(db.outbox).get()).where((o) => o.targetTable == 'items'),
          hasLength(2)); // đồng bộ lên Sheets

    });

    test('xóa nhóm: mặt hàng về "Khác" (không bị xóa); nhóm hệ thống được bảo vệ',
        () async {
      await item('A', StockKind.pesticide, 'Tạm');
      await repo.addItemGroup(StockKind.pesticide, 'Tạm');
      expect(await repo.deleteItemGroup(StockKind.pesticide, 'Tạm'), 1);
      expect(await groupsOf(StockKind.pesticide), [null]);
      expect(await repo.customGroups(StockKind.pesticide), isEmpty);
      expect(await db.select(db.items).get(), hasLength(1));

      await expectLater(repo.renameItemGroup(StockKind.pesticide, 'Thuốc BVTV', 'X'),
          throwsA(isA<GardenException>()));
      await expectLater(repo.deleteItemGroup(StockKind.pesticide, 'Phân bón gốc'),
          throwsA(isA<GardenException>()));
      await expectLater(repo.renameItemGroup(StockKind.pesticide, 'Tạm', ' '),
          throwsA(isA<GardenException>()));
    });
  });
}
