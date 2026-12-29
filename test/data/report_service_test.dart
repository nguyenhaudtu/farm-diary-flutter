import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/db_writes.dart';
import 'package:farm_diary/data/repositories/farm_queries.dart';
import 'package:farm_diary/data/repositories/image_repository.dart';
import 'package:farm_diary/data/repositories/settings_repository.dart';
import 'package:farm_diary/data/repositories/shift_repository.dart';
import 'package:farm_diary/data/repositories/stock_repository.dart';
import 'package:farm_diary/data/demo/demo_seeder.dart';
import 'package:farm_diary/data/system/report_service.dart';
import 'package:farm_diary/domain/models/export_report.dart';
import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/services/export_period.dart';
import 'package:farm_diary/domain/services/image_compress.dart';
import 'package:farm_diary/domain/services/money_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late DbWrites writes;
  late StockRepository stock;
  late ShiftRepository shifts;
  final now = DateTime.now();

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    writes = DbWrites(db);
    stock = StockRepository(db, writes);
    shifts = ShiftRepository(db, writes, stock);
  });
  tearDown(() => db.close());

  ExportSheet sheet(ExportReport r, String name) =>
      r.sheets.firstWhere((s) => s.name == name);

  num sum(ExportSheet s, String col, [bool Function(List<Object?>)? where]) {
    final i = s.columns.indexWhere((c) => c.name == col);
    return s.rows
        .where((r) => where?.call(r) ?? true)
        .fold<num>(0, (a, r) => a + ((r[i] as num?) ?? 0));
  }

  num kpi(ExportReport r, String name) =>
      sheet(r, 'Tổng quan').rows.firstWhere((x) => x[0] == name)[1]! as num;

  Future<void> demo() => DemoSeeder(
        db: db,
        writes: writes,
        stock: stock,
        shifts: shifts,
        settings: SettingsRepository(db),
      ).run();

  test('dữ liệu mẫu: số tổng quan khớp thống kê của app và các bảng', () async {
    await demo();
    final svc = ReportService(db);
    for (final kind in [ExportPeriodKind.month, ExportPeriodKind.all]) {
      final p = ExportPeriod(kind, back: kind.steps ? 1 : 0);
      final r = await svc.build(period: p, seasons: const [], now: now);
      final span = p.span(now, const []);
      final q = FarmQueries(db);
      final used = CostStats.of(
          facts: await q.watchCostFacts().first,
          expenses: await q.watchExpenses().first,
          span: span);
      expect(used.total, greaterThan(0));
      expect(kpi(r, 'Tổng chi, tính theo đã dùng (đ)'), used.total);
      expect(
          sum(sheet(r, 'Phân thuốc theo ca'), 'Thành tiền (đ)',
              (x) => x.last == 'Có'),
          used.drug + used.supply);
      expect(
          sum(sheet(r, 'Công làm'), 'Thành tiền (đ)',
              (x) => x[8] != 'Ca chưa làm'),
          used.labor);
      expect(sum(sheet(r, 'Chi phí khác'), 'Số tiền (đ)'), used.other);
      expect(kpi(r, 'Số ca làm'), sheet(r, 'Ca làm').rows.length);
      expect(
          sum(sheet(r, 'Thu chi theo tháng'), 'Tổng chi theo đã mua (đ)'),
          kpi(r, 'Tổng chi, tính theo đã mua (đ)'));
      // Mọi dòng đủ cột, đúng kiểu.
      for (final s in r.sheets) {
        for (final row in s.rows) {
          expect(row.length, s.columns.length, reason: s.name);
          for (final (i, c) in s.columns.indexed) {
            final ok = switch (c.type) {
              ExportType.text => row[i] is String?,
              ExportType.date => row[i] is DateTime?,
              _ => row[i] is num?,
            };
            expect(ok, isTrue, reason: '${s.name} › ${c.name}: ${row[i]}');
          }
        }
      }
    }
  });

  test('ẩn tên người làm ở mọi bảng, kể cả ghi chú', () async {
    final d = DateTime(now.year, now.month);
    await shifts.create(ShiftInput(
      workTypes: const [WorkType.tiaCanh],
      date: d,
      status: ShiftStatus.done,
      note: 'Chú Bảy làm chậm, Chú Bảy Lớn làm nhanh',
      labor: const [
        LaborInput(worker: 'Chú Bảy', unitPrice: 300000),
        LaborInput(worker: 'Chú Bảy Lớn', unitPrice: 250000),
      ],
    ));
    final svc = ReportService(db);
    Future<String> md(bool anon) async {
      final r = await svc.build(
          period: const ExportPeriod(ExportPeriodKind.month),
          seasons: const [],
          now: now,
          anonymous: anon);
      final f = await svc.files(r, markdown: true, excel: false);
      return utf8.decode(f.single.bytes);
    }

    expect(await md(false), contains('Chú Bảy Lớn'));
    final hidden = await md(true);
    expect(hidden, isNot(contains('Chú Bảy')));
    expect(hidden, contains('Người 1 làm chậm, Người 2 làm nhanh'));
  });

  test('ảnh: chỉ ca trong kỳ, thiếu ảnh gốc thì báo khoảng cần tải', () async {
    final repo = ImageRepository(db);
    final pic = ImageCompress.run(img.encodePng(img.Image(width: 80, height: 60)))!;
    final blob = await repo.put(pic);
    Future<void> shift(DateTime d, List<Map<String, Object?>> images) async {
      final id = await shifts.create(ShiftInput(
          workTypes: const [WorkType.tuoi], date: d, status: ShiftStatus.done));
      await (db.update(db.shifts)..where((s) => s.id.equals(id)))
          .write(ShiftsCompanion(images: Value(images)));
    }

    final d = DateTime(now.year, now.month);
    await shift(d, [
      {'id': 'p1', 'local': blob, 'shotDate': d.toIso8601String().substring(0, 10)},
      {'id': 'p2', 'fileId': 'drive', 'shotDate': d.toIso8601String().substring(0, 10)},
    ]);
    await shift(DateTime(now.year, now.month - 3), [
      {'id': 'p3', 'local': blob},
    ]);
    final svc = ReportService(db);
    const p = ExportPeriod(ExportPeriodKind.month);
    final r = await svc.build(period: p, seasons: const [], now: now);
    expect(r.photos.map((x) => x.code), ['A001', 'A002']);
    expect(r.photos.where((x) => x.blobId == null), hasLength(1));
    expect((await svc.missingRange(r))!.$1, d);
    final files = await svc.files(r, markdown: true, excel: true);
    expect(files.map((f) => f.name.split('.').last), ['md', 'xlsx', 'pdf']);
    expect(latin1.decode(files.last.bytes), contains('/Count 1'));

    final none =
        await svc.build(period: p, seasons: const [], now: now, images: false);
    expect(none.photos, isEmpty);
    expect(await svc.files(none, markdown: true, excel: false), hasLength(1));
  });

  // Ghi file ra thư mục để xem bằng mắt: --dart-define=OUT=<thư mục>.
  const outDir = String.fromEnvironment('OUT');
  test('ghi file mẫu', () async {
    await demo();
    final src = img.Image(width: 1280, height: 960);
    img.fill(src, color: img.ColorRgb8(70, 140, 80));
    img.fillCircle(src, x: 640, y: 480, radius: 200, color: img.ColorRgb8(240, 200, 60));
    final blob = await ImageRepository(db).put(ImageCompress.run(img.encodeJpg(src))!);
    await db.customStatement(
        "UPDATE shifts SET images = '[{\"id\":\"a\",\"local\":\"$blob\"}]' "
        'WHERE id IN (SELECT id FROM shifts LIMIT 3)');
    final svc = ReportService(db);
    final r = await svc.build(
        period: const ExportPeriod(ExportPeriodKind.all),
        seasons: const [],
        now: now,
        trees: 415);
    for (final f in await svc.files(r, markdown: true, excel: true)) {
      File('$outDir/${f.name}').writeAsBytesSync(f.bytes);
    }
  }, skip: outDir.isEmpty);
}
