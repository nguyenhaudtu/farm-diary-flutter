import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/farm_queries.dart';
import 'package:farm_diary/data/repositories/money_repository.dart';
import 'package:farm_diary/data/repositories/shift_repository.dart';
import 'package:farm_diary/data/repositories/stock_repository.dart';
import 'package:farm_diary/data/repositories/undo_repository.dart';
import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/models/money_entry.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/models/stock_item.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late UndoRepository undo;
  late ShiftRepository shifts;
  late StockRepository stock;
  late MoneyRepository money;
  late FarmQueries q;
  final d1 = DateTime.now().subtract(const Duration(days: 3));
  final d2 = DateTime.now().subtract(const Duration(days: 2));

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    undo = UndoRepository(db);
    stock = StockRepository(db, undo);
    shifts = ShiftRepository(db, undo, stock);
    money = MoneyRepository(db, undo);
    q = FarmQueries(db);
  });
  tearDown(() => db.close());

  Future<List<LaborEntry>> labor() => q.watchLabor().first;

  Future<void> twoDays() async {
    await shifts.create(ShiftInput(
      workTypes: const [WorkType.tiaCanh],
      date: d1,
      status: ShiftStatus.done,
      labor: const [LaborInput(worker: 'Tư', unitPrice: 300000)],
    ));
    await shifts.create(ShiftInput(
      workTypes: const [WorkType.tuoi],
      date: d2,
      status: ShiftStatus.done,
      labor: const [
        LaborInput(worker: 'Tư', unitPrice: 300000),
        LaborInput(worker: 'Năm', unitPrice: 250000),
      ],
    ));
  }

  test('công của ca Chưa làm không tính; có đầu việc từ loại việc', () async {
    await twoDays();
    await shifts.create(ShiftInput(
      workTypes: const [WorkType.tuoi],
      date: DateTime.now().add(const Duration(days: 5)),
      labor: const [LaborInput(worker: 'Tư', unitPrice: 999)],
    ));
    final l = await labor();
    expect(l, hasLength(3));
    expect(l.every((e) => e.task.isNotEmpty), isTrue);
    expect(l.any((e) => e.amount == 999), isFalse);
  });

  test('trả công: tích ngày công → đã trả; xóa phiếu → mở lại; Hoàn tác', () async {
    await twoDays();
    final tu = (await labor()).where((e) => e.worker == 'Tư').toList();
    final pid = await money.pay(
      worker: 'Tư',
      date: DateTime.now(),
      laborIds: [for (final e in tu) e.id],
      debt: 50000,
      note: 'đợt 1',
    );
    var pays = await q.watchPayments().first;
    expect(pays.single.amount, 650000);
    expect(pays.single.debt, 50000);
    expect(pays.single.laborIds.toSet(), {for (final e in tu) e.id});
    expect((await labor()).where((e) => e.worker == 'Tư').every((e) => e.paid),
        isTrue);

    // Không trả lại ngày công đã trả.
    expect(
      () => money.pay(
          worker: 'Tư', date: DateTime.now(), laborIds: [tu.first.id]),
      throwsA(isA<MoneyException>()),
    );

    // Sửa: bỏ một ngày công và bỏ nợ riêng.
    await money.updatePayment(pid,
        date: DateTime.now(), laborIds: [tu.first.id], debt: 0);
    pays = await q.watchPayments().first;
    expect(pays.single.amount, 300000);
    expect((await labor()).where((e) => e.paid), hasLength(1));

    await money.deletePayment(pid);
    expect(await q.watchPayments().first, isEmpty);
    expect((await labor()).any((e) => e.paid), isFalse);

    await undo.undo(); // lại có phiếu và công đã trả
    pays = await q.watchPayments().first;
    expect(pays, hasLength(1));
    expect((await labor()).where((e) => e.paid), hasLength(1));
  });

  test('trả không hợp lệ: không chọn gì / công người khác', () async {
    await twoDays();
    expect(() => money.pay(worker: 'Tư', date: DateTime.now()),
        throwsA(isA<MoneyException>()));
    final nam = (await labor()).firstWhere((e) => e.worker == 'Năm');
    expect(
        () => money.pay(
            worker: 'Tư', date: DateTime.now(), laborIds: [nam.id]),
        throwsA(isA<MoneyException>()));
  });

  test('chi phí khác: thêm / sửa / xóa, mỗi lần một bước Hoàn tác', () async {
    final id = await money.addExpense(ExpenseInput(
        date: d1, category: ExpenseCategory.dien, amount: 800000, name: 'Tiền điện'));
    var e = await q.watchExpenses().first;
    expect(e.single.category, 'Điện');
    expect(e.single.name, 'Tiền điện');

    await money.updateExpense(
        id,
        ExpenseInput(
            date: d2, category: ExpenseCategory.xang, amount: 500000));
    e = await q.watchExpenses().first;
    expect(e.single.category, 'Xăng');
    expect(e.single.amount, 500000);

    await money.deleteExpense(id);
    expect(await q.watchExpenses().first, isEmpty);
    await undo.undo();
    expect(await q.watchExpenses().first, hasLength(1));

    expect(
        () => money.addExpense(ExpenseInput(
            date: d1, category: ExpenseCategory.khac, amount: 0)),
        throwsA(isA<MoneyException>()));
  });

  test('cost facts: tách phân thuốc / vật tư / công, bỏ ca Chưa làm', () async {
    final a = await stock.createItem(
        kind: StockKind.pesticide, name: 'Aliette', unit: 'gói',
        initialQty: 50, initialPrice: 1000);
    final b = await stock.createItem(
        kind: StockKind.supply, name: 'Dây', unit: 'cuộn',
        initialQty: 50, initialPrice: 2000);
    await shifts.create(ShiftInput(
      workTypes: const [WorkType.phunLa],
      date: d1,
      status: ShiftStatus.done,
      materials: [MaterialInput(itemId: a, qty: 2), MaterialInput(itemId: b, qty: 1)],
      labor: const [LaborInput(worker: 'Tư', unitPrice: 300000)],
    ));
    await shifts.create(ShiftInput(
      workTypes: const [WorkType.phunLa],
      date: DateTime.now().add(const Duration(days: 4)),
      materials: [MaterialInput(itemId: a, qty: 9)],
    ));
    final f = await q.watchCostFacts().first;
    int sum(CostBucket k) =>
        f.where((x) => x.bucket == k).fold(0, (s, x) => s + x.amount);
    expect(sum(CostBucket.drug), 2000);
    expect(sum(CostBucket.supply), 2000);
    expect(sum(CostBucket.labor), 300000);

    // Đã mua: theo phiếu nhập (tồn đầu 50 × giá), gồm cả phần chưa dùng.
    final p = await q.watchPurchaseFacts().first;
    int bought(CostBucket k) =>
        p.where((x) => x.bucket == k).fold(0, (s, x) => s + x.amount);
    expect(bought(CostBucket.drug), 50000);
    expect(bought(CostBucket.supply), 100000);
    expect(p.where((x) => x.bucket == CostBucket.labor), isEmpty);
    expect(p.firstWhere((x) => x.itemId == a).qty, 50);
  });

  test('thu hoạch: tự đánh số đợt, sửa hạng, xóa, Hoàn tác', () async {
    await db.into(db.seasons).insert(SeasonsCompanion.insert(
        id: 's1', name: 'Vụ 2026', startDate: Value(DateTime(2026, 1, 1))));
    final id1 = await money.addHarvest(HarvestInput(
      seasonId: 's1',
      date: d1,
      grades: const [
        GradeInput(HarvestGrade.a, 100, 100000),
        GradeInput(HarvestGrade.b, 0, 0), // bỏ qua hạng 0 kg
      ],
    ));
    final id2 = await money.addHarvest(HarvestInput(
      seasonId: 's1',
      date: d2,
      grades: const [GradeInput(HarvestGrade.kem, 10, 20000)],
    ));
    var h = await q.watchHarvest().first;
    expect(h.map((b) => b.batchNo).toSet(), {1, 2});
    expect(h.firstWhere((b) => b.id == id1).grades, hasLength(1));
    expect(h.firstWhere((b) => b.id == id1).revenue, 10000000);

    await money.updateHarvest(
        id2,
        HarvestInput(
          seasonId: 's1',
          date: d2,
          grades: const [
            GradeInput(HarvestGrade.c, 5, 30000),
            GradeInput(HarvestGrade.dat, 2, 10000),
          ],
        ));
    h = await q.watchHarvest().first;
    final b2 = h.firstWhere((b) => b.id == id2);
    expect(b2.grades.map((g) => g.grade),
        [HarvestGrade.c, HarvestGrade.dat]);

    await money.deleteHarvest(id1);
    expect((await q.watchHarvest().first).map((b) => b.id), [id2]);
    await undo.undo();
    expect(await q.watchHarvest().first, hasLength(2));

    expect(
        () => money.addHarvest(
            HarvestInput(seasonId: 's1', date: d1, grades: const [])),
        throwsA(isA<MoneyException>()));
    // Đợt kế tiếp sau khi xóa mềm vẫn tăng.
    expect(await money.nextBatchNo('s1'), 3);
  });
}
