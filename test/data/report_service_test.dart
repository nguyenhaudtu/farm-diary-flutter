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
import 'package:farm_diary/domain/models/report_doc.dart';
import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/models/money_entry.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/models/stock_item.dart';
import 'package:farm_diary/domain/services/export_period.dart';
import 'package:farm_diary/domain/services/image_compress.dart';
import 'package:farm_diary/domain/services/money_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../helpers/pdf_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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

  Future<void> demo() => DemoSeeder(
        db: db,
        writes: writes,
        stock: stock,
        shifts: shifts,
        settings: SettingsRepository(db),
      ).run();

  const month = ExportPeriod(ExportPeriodKind.month);
  Iterable<ReportTable> tables(ReportDoc r) =>
      r.parts.expand((p) => p.blocks).whereType<ReportTable>();
  int money(String s) => int.parse(s.replaceAll(RegExp(r'[^\d-]'), ''));

  test('dữ liệu mẫu: chi phí, công khớp thống kê của app', () async {
    await demo();
    final svc = ReportService(db);
    for (final kind in [ExportPeriodKind.month, ExportPeriodKind.all]) {
      final p = ExportPeriod(kind, back: kind.steps ? 1 : 0);
      final span = p.span(now, const []);
      final q = FarmQueries(db);
      final costs = await q.watchCostFacts().first;
      final want = CostStats.of(facts: [
        for (final f in costs)
          if (f.bucket == CostBucket.labor) f,
        ...await q.watchPurchaseFacts().first,
      ], expenses: await q.watchExpenses().first, span: span);
      final r = await svc.build(
          section: ReportSection.money, period: p, seasons: const [], now: now);
      ReportTable table(String t) => tables(r).firstWhere((x) => x.title == t);
      int sum(String t, int col) =>
          table(t).rows.fold(0, (a, r) => a + money(r[col]));
      expect(want.total, greaterThan(0));
      expect(money(table('Tổng chi trong kỳ').total![1]), want.total);
      expect(sum('Tổng chi trong kỳ', 1), want.total);
      expect(sum('Chi phí khác', 3), want.other);
      expect(sum('Mua phân thuốc, vật tư', 4), want.drug + want.supply);
      expect(sum('Công làm theo ngày', 4), want.labor);
      expect(sum('Công nợ từng người', 2), want.labor);
    }
  });

  test('ca làm: mỗi ca một phần đủ bảng; chọn ca nào ra ca đó', () async {
    await demo();
    final svc = ReportService(db);
    const all = ExportPeriod(ExportPeriodKind.all);
    final span = all.span(now, const []);
    Future<ReportDoc> build([Set<String>? ids]) => svc.build(
        section: ReportSection.shifts,
        period: all,
        seasons: const [],
        now: now,
        ids: ids);
    final list = await svc.options(section: ReportSection.shifts, span: span);
    final every = await build();
    expect(list, isNotEmpty);
    expect(every.parts, hasLength(list.length));
    for (final t in tables(every)) {
      for (final row in [...t.rows, if (t.total != null) t.total!]) {
        expect(row, hasLength(t.columns.length), reason: t.title);
      }
    }
    // Mới nhất đứng đầu danh sách chọn, trong file xếp theo ngày.
    final two = await build({list[0].id, list[1].id});
    expect(two.parts, hasLength(2));
    expect(two.parts.last.title, list.first.title);
    final pdf = PdfText((await svc.file(two)).bytes);
    expect(pdf.pages, greaterThanOrEqualTo(1));
    expect(pdf.text, contains(list.first.title.replaceAll(' ', '')));
  });

  test('phân thuốc: mặt hàng có dùng hoặc có phiếu trong kỳ, kèm ca đã dùng',
      () async {
    final d = DateTime(now.year, now.month);
    Future<String> item(String name) => stock.createItem(
        kind: StockKind.pesticide, name: name, unit: 'kg', groupName: 'Trừ nấm');
    final a = await item('Aliette');
    await item('Bỏ không');
    await shifts.create(ShiftInput(
      workTypes: const [WorkType.phunLa],
      date: d,
      materials: [MaterialInput(itemId: a, qty: 1.5)],
    ));
    final svc = ReportService(db);
    final list = await svc.options(
        section: ReportSection.items, span: month.span(now, const []));
    expect(list.map((o) => o.title), ['Aliette']);
    expect(list.single.detail, contains('1 ca'));
    final r = await svc.build(
        section: ReportSection.items,
        period: month,
        seasons: const [],
        now: now);
    final used = tables(r).firstWhere((t) => t.title.startsWith('Các ca'));
    expect(used.rows.single[3], '1,5 kg');
    expect(
        (await svc.options(
                section: ReportSection.items,
                span: const ExportPeriod(ExportPeriodKind.all)
                    .span(now, const [])))
            .map((o) => o.title),
        ['Aliette', 'Bỏ không']);
  });

  test('ẩn tên người làm, kể cả trong ghi chú', () async {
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
    Future<String> text(ReportSection s, bool anon) async => PdfText((await svc
                .file(await svc.build(
                    section: s,
                    period: month,
                    seasons: const [],
                    now: now,
                    anonymous: anon)))
            .bytes)
        .text;

    for (final s in [ReportSection.shifts, ReportSection.money]) {
      expect(await text(s, false), contains('ChúBảyLớn'));
      final hidden = await text(s, true);
      expect(hidden, isNot(contains('ChúBảy')));
      expect(hidden, contains('Người2'));
    }
    expect(await text(ReportSection.shifts, true),
        contains('Người1làmchậm,Người2làmnhanh'));
  });

  test('ảnh gắn đúng ca, thiếu ảnh gốc thì báo khoảng cần tải', () async {
    final repo = ImageRepository(db);
    final pic = ImageCompress.run(img.encodePng(img.Image(width: 80, height: 60)))!;
    final blob = await repo.put(pic);
    Future<String> shift(DateTime d, List<Map<String, Object?>> images) async {
      final id = await shifts.create(ShiftInput(
          workTypes: const [WorkType.tuoi], date: d, status: ShiftStatus.done));
      await (db.update(db.shifts)..where((s) => s.id.equals(id)))
          .write(ShiftsCompanion(images: Value(images)));
      return id;
    }

    final d = DateTime(now.year, now.month);
    final day = d.toIso8601String().substring(0, 10);
    final a = await shift(d, [
      {'id': 'p1', 'local': blob, 'shotDate': day},
      {'id': 'p2', 'fileId': 'drive', 'shotDate': day},
    ]);
    await shift(d, const []);
    await shift(DateTime(now.year, now.month - 3), [
      {'id': 'p3', 'local': blob},
    ]);
    final svc = ReportService(db);
    Future<ReportDoc> build({bool images = true}) => svc.build(
        section: ReportSection.shifts,
        period: month,
        seasons: const [],
        now: now,
        images: images);
    final r = await build();
    expect(r.parts.map((p) => p.photos.length), unorderedEquals([2, 0]));
    expect(r.photos.where((x) => x.blobId == null), hasLength(1));
    expect((await svc.missingRange(r))!.$1, d);
    final f = await svc.file(r);
    expect(f.name, startsWith('farm-diary_ca-lam_'));
    expect(f.name, endsWith('.pdf'));
    expect(PdfText(f.bytes).images, 1);
    final o = await svc.options(
        section: ReportSection.shifts, span: month.span(now, const []));
    expect(o.firstWhere((x) => x.id == a).detail, contains('2 ảnh'));

    final none = await build(images: false);
    expect(none.photos, isEmpty);
    expect(await svc.missingRange(none), isNull);
  });

  // Ghi file ra thư mục để xem bằng mắt: --dart-define=OUT=<thư mục>.
  const outDir = String.fromEnvironment('OUT');
  test('ghi file mẫu', () async {
    await demo();
    final src = img.Image(width: 1280, height: 960);
    img.fill(src, color: img.ColorRgb8(70, 140, 80));
    img.fillCircle(src, x: 640, y: 480, radius: 200, color: img.ColorRgb8(240, 200, 60));
    final blob = await ImageRepository(db).put(ImageCompress.run(img.encodeJpg(src))!);
    final tall = await ImageRepository(db).put(ImageCompress.run(
        img.encodeJpg(img.copyRotate(src, angle: 90)))!);
    final ids = await db
        .customSelect("SELECT id FROM shifts WHERE status != 'planned' ORDER BY date")
        .get();
    for (final (i, r) in ids.indexed) {
      final n = const [0, 0, 0, 3, 0, 1, 6, 0, 0, 9, 2, 12, 4][i % 13];
      final list = [
        for (var k = 0; k < n; k++)
          '{"id":"$i-$k","local":"${k.isEven ? blob : tall}"}',
      ].join(',');
      await db.customStatement('UPDATE shifts SET images = ? WHERE id = ?',
          ['[$list]', r.read<String>('id')]);
    }
    await db.customStatement(
        "UPDATE items SET images = '[{\"id\":\"d\",\"local\":\"$tall\",\"tag\":\"bao_bi\"}]'");
    final svc = ReportService(db);
    for (final s in ReportSection.values) {
      final r = await svc.build(
          section: s,
          period: const ExportPeriod(ExportPeriodKind.all),
          seasons: const [],
          now: now);
      final f = await svc.file(r);
      File('$outDir/${f.name}').writeAsBytesSync(f.bytes);
    }
  }, skip: outDir.isEmpty);
}
