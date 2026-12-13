import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/shift_repository.dart';
import 'package:farm_diary/data/repositories/stock_repository.dart';
import 'package:farm_diary/data/repositories/undo_repository.dart';
import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/models/stock_item.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late UndoRepository undo;
  late StockRepository stock;
  late ShiftRepository shifts;
  late String a, b;
  final day = DateTime.now().add(const Duration(days: 10));

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    undo = UndoRepository(db);
    stock = StockRepository(db, undo);
    shifts = ShiftRepository(db, undo, stock);
    a = await stock.createItem(
        kind: StockKind.pesticide, name: 'Aliette', unit: 'gói',
        initialQty: 50, initialPrice: 1000);
    b = await stock.createItem(
        kind: StockKind.pesticide, name: 'Humic', unit: 'chai',
        initialQty: 50, initialPrice: 2000);
  });
  tearDown(() => db.close());

  test('inputOf nạp đủ nội dung; asCopy bỏ ảnh / mẫu, thành ca dự kiến', () async {
    final id = await shifts.create(ShiftInput(
      workTypes: const [WorkType.phunLa, WorkType.tuoi],
      date: day,
      stage: GrowthStage.nuoiTrai,
      waterMin: 20,
      note: 'Nhớ pha riêng',
      tplName: 'Phun định kỳ',
      images: const [
        {'id': 'x'}
      ],
      materials: [
        MaterialInput(itemId: a, qty: 2),
        MaterialInput(itemId: b, qty: 1.5),
      ],
      labor: const [
        LaborInput(worker: 'Anh Tư', unitPrice: 300000, task: 'Phun'),
      ],
    ));
    final i = await shifts.inputOf(id);
    expect(i.workTypes, [WorkType.phunLa, WorkType.tuoi]);
    expect(i.stage, GrowthStage.nuoiTrai);
    expect(i.waterMin, 20);
    expect(i.note, 'Nhớ pha riêng');
    expect(i.tplName, 'Phun định kỳ');
    expect(i.images, hasLength(1));
    expect(i.materials.map((m) => m.itemId), [a, b]);
    expect(i.labor.single.worker, 'Anh Tư');

    final copy = i.asCopy(day.add(const Duration(days: 1)), days: 3);
    expect(copy.tplName, isNull);
    expect(copy.images, isEmpty);
    expect(copy.days, 3);
    expect(copy.status, ShiftStatus.planned);
    expect(copy.materials, hasLength(2));
    final id2 = await shifts.create(copy);
    expect((await shifts.members(id2)).length, 3);
  });

  test('ca mẫu: lưu / liệt kê theo tên / bỏ mẫu, mỗi lần 1 bước Hoàn tác', () async {
    final s1 = await shifts.create(ShiftInput(
        workTypes: const [WorkType.tuoi], date: day, waterMin: 20));
    final s2 = await shifts.create(ShiftInput(
        workTypes: const [WorkType.tuoi], date: day.add(const Duration(days: 1))));
    await shifts.saveTemplate(s1, '  Tưới 20p  ');
    await shifts.saveTemplate(s2, 'Tưới 20p'); // trùng tên → chỉ hiện 1
    var t = await shifts.watchTemplates().first;
    expect(t, hasLength(1));
    expect(t.single.tplName, 'Tưới 20p');

    await shifts.saveTemplate(s2, null);
    await shifts.saveTemplate(s1, '');
    expect(await shifts.watchTemplates().first, isEmpty);
    await undo.undo();
    t = await shifts.watchTemplates().first;
    expect(t, hasLength(1));
    expect(await shifts.inputOf(s1), isA<ShiftInput>());
  });

  test('người làm: giá / kiểu công gần nhất của mỗi người', () async {
    await shifts.create(ShiftInput(
      workTypes: const [WorkType.tuoi],
      date: day,
      labor: const [
        LaborInput(worker: 'Anh Tư', unitPrice: 250000),
        LaborInput(worker: 'Chị Năm', unitPrice: 30000, kind: PayType.gio),
      ],
    ));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await shifts.create(ShiftInput(
      workTypes: const [WorkType.tuoi],
      date: day.add(const Duration(days: 1)),
      labor: const [LaborInput(worker: 'Anh Tư', unitPrice: 300000)],
    ));
    final r = await shifts.workerRates();
    expect(r.map((e) => e.worker).toSet(), {'Anh Tư', 'Chị Năm'});
    expect(r.firstWhere((e) => e.worker == 'Anh Tư').unitPrice, 300000);
    final nam = r.firstWhere((e) => e.worker == 'Chị Năm');
    expect(nam.kind, PayType.gio);
    expect(nam.unitPrice, 30000);
  });

  test('đề xuất giai đoạn theo vụ / chu kỳ', () async {
    expect(await shifts.suggestStage(DateTime(2026, 6, 10)), isNull);

    await db.into(db.seasons).insert(SeasonsCompanion.insert(
        id: 'ss1', name: 'Vụ 2026', startDate: Value(DateTime(2026, 1, 1))));
    expect(await shifts.suggestStage(DateTime(2026, 6, 10)),
        GrowthStage.nuoiBong);
    expect(await shifts.suggestStage(DateTime(2026, 2, 10)),
        GrowthStage.phucHoi);

    await db.into(db.cycles).insert(CyclesCompanion.insert(
        id: 'c1',
        seasonId: const Value('ss1'),
        bloomStartDate: Value(DateTime(2026, 5, 1)),
        pollinationDate: Value(DateTime(2026, 6, 1))));
    expect(await shifts.suggestStage(DateTime(2026, 10, 1)),
        GrowthStage.thuHoach); // 122 ngày sau xổ nhụy
    expect(await shifts.suggestStage(DateTime(2026, 8, 10)),
        GrowthStage.nuoiTrai);
  });
}
