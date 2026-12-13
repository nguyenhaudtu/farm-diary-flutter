import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/farm_queries.dart';
import 'package:farm_diary/data/repositories/settings_repository.dart';
import 'package:farm_diary/data/repositories/shift_repository.dart';
import 'package:farm_diary/data/repositories/stock_repository.dart';
import 'package:farm_diary/data/repositories/undo_repository.dart';
import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/models/money_entry.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/models/stock_item.dart';
import 'package:farm_diary/domain/services/day.dart';
import 'package:farm_diary/domain/services/shift_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late UndoRepository undo;
  late StockRepository stock;
  late ShiftRepository shifts;
  late DateTime now;
  late String itemId;

  DateTime day(int offset) => Day.add(Day.of(now), offset);

  Future<ItemRow> item() => stock.item(itemId);
  Future<ShiftRow> shiftRow(String id) => shifts.shift(id);
  /// Phiếu theo ca còn hiệu lực (chưa xóa mềm).
  Future<List<StockMoveRow>> movesOf(String shiftId) => (db.select(db.stockMoves)
        ..where((m) => m.source.equals(shiftId) & m.deleted.equals(false)))
      .get();

  setUp(() async {
    now = DateTime(2026, 11, 26, 10);
    db = AppDatabase(NativeDatabase.memory());
    undo = UndoRepository(db);
    stock = StockRepository(db, undo);
    shifts = ShiftRepository(db, undo, stock, clock: () => now);
    itemId = await stock.createItem(
      kind: StockKind.pesticide,
      name: 'Kali trắng',
      unit: 'kg',
      initialQty: 10,
      initialPrice: 100000,
      initialDate: day(-10),
    );
  });

  tearDown(() => db.close());

  ShiftInput input(
    DateTime date, {
    int days = 1,
    ShiftStatus status = ShiftStatus.planned,
    double qty = 3,
  }) =>
      ShiftInput(
        workTypes: const [WorkType.boPhan],
        date: date,
        days: days,
        status: status,
        materials: [MaterialInput(itemId: itemId, qty: qty)],
        labor: const [
          LaborInput(worker: 'Anh Tư', task: 'Bỏ phân', unitPrice: 300000),
        ],
      );

  group('Schema khớp Code12.gs', () {
    test('đủ 17 bảng đồng bộ, mỗi bảng có id/updated_at/synced_at/deleted',
        () async {
      final names = {for (final t in db.allTables) t.actualTableName};
      expect(names.containsAll(AppDatabase.syncedTables), isTrue);
      expect(AppDatabase.syncedTables.length, 17);
      for (final t in db.allTables) {
        if (!AppDatabase.syncedTables.contains(t.actualTableName)) continue;
        final cols = {for (final c in t.$columns) c.name};
        expect(cols.containsAll({'id', 'updated_at', 'synced_at', 'deleted'}),
            isTrue,
            reason: t.actualTableName);
      }
    });

    test('danh mục lưu theo mã PWA', () async {
      final id = await shifts.create(input(day(0)));
      final raw = await db
          .customSelect('SELECT work_types, status FROM shifts WHERE id = ?',
              variables: [Variable(id)])
          .getSingle();
      expect(raw.read<String>('work_types'), '["bo_phan"]');
      final kind = await db
          .customSelect('SELECT kind FROM items WHERE id = ?',
              variables: [Variable(itemId)])
          .getSingle();
      expect(kind.read<String>('kind'), 'phan_thuoc');
      final mv = await db
          .customSelect('SELECT type, source FROM stock_moves WHERE item_id = ?',
              variables: [Variable(itemId)])
          .getSingle();
      expect(mv.read<String>('type'), 'nhap');
      expect(mv.read<String>('source'), 'nhap_moi');
    });

    test('mỗi thao tác lưu → hàng đợi outbox (gộp theo bảng + id)', () async {
      await db.delete(db.outbox).go();
      final id = await shifts.create(input(day(0)));
      await shifts.setStatus(id, ShiftStatus.done);
      final box = await db.select(db.outbox).get();
      final keys = {for (final o in box) '${o.targetTable}|${o.rowId}'};
      expect(keys, contains('shifts|$id'));
      expect(keys, contains('items|$itemId'));
      expect(box.where((o) => o.rowId == id).length, 1);
      expect(box.any((o) => o.targetTable.startsWith('undo')), isFalse);

      // Khóa cục bộ không đẩy lên Sheets.
      await db.delete(db.outbox).go();
      final settings = SettingsRepository(db);
      await settings.set('ui.diaryView', 'week');
      await settings.set('garden.name', 'Vườn nhà');
      expect((await db.select(db.outbox).get()).map((o) => o.rowId),
          ['garden.name']);
    });
  });

  group('Kho — bình quân gia quyền qua repository', () {
    test('nhập thêm cập nhật tồn, BQ, giá & ngày nhập gần nhất', () async {
      await stock.addMove(
        itemId: itemId,
        type: StockMoveType.nhap,
        date: day(-5),
        qty: 30,
        unitCost: 200000,
      );
      final it = await item();
      expect(it.qtyOnHand, 40);
      expect(it.avgCost, closeTo(175000, 1e-6));
      expect(it.price, 200000);
      expect(Day.same(it.lastInDate!, day(-5)), isTrue);
    });

    test('xuất vượt tồn bị chặn', () async {
      expect(
        () => stock.addMove(
            itemId: itemId, type: StockMoveType.xuat, date: day(0), qty: 11),
        throwsA(isA<InsufficientStockException>()),
      );
      expect((await item()).qtyOnHand, 10);
    });

    test('kiểm kê ghi phần chênh lệch', () async {
      await stock.adjustTo(itemId: itemId, actual: 7.5, date: day(0));
      final mv = await (db.select(db.stockMoves)
            ..where((m) => m.type.equalsValue(StockMoveType.dieuChinh)))
          .getSingle();
      expect(mv.qty, -2.5);
      expect((await item()).qtyOnHand, 7.5);
      expect(await stock.adjustTo(itemId: itemId, actual: 7.5, date: day(0)),
          isNull);
    });

    test('gộp mặt hàng: dồn lịch sử, BQ tính lại, mặt hàng nguồn xóa mềm',
        () async {
      final other = await stock.createItem(
        kind: StockKind.pesticide,
        name: 'Kali trang',
        unit: 'kg',
        initialQty: 10,
        initialPrice: 300000,
        initialDate: day(-3),
      );
      await stock.merge(fromId: other, intoId: itemId);
      final it = await item();
      expect(it.qtyOnHand, 20);
      expect(it.avgCost, closeTo(200000, 1e-6));
      expect(it.price, 300000);
      final gone = await stock.item(other);
      expect(gone.deleted, isTrue);
      expect(gone.note, contains('Kali trắng'));
      expect(gone.qtyOnHand, 0);
    });
  });

  group('Ca trong ngày — trừ / hoàn kho theo trạng thái', () {
    test('Chưa làm không trừ; Đang làm trừ; về Chưa làm hoàn lại; Đã làm trừ',
        () async {
      final id = await shifts.create(input(day(0)));
      expect((await item()).qtyOnHand, 10);
      expect(await movesOf(id), isEmpty);

      await shifts.setStatus(id, ShiftStatus.inProgress);
      expect((await item()).qtyOnHand, 7);
      final moves = await movesOf(id);
      expect(moves.single.type, StockMoveType.xuat);
      expect(moves.single.qty, 3);
      expect(moves.single.unitCost, 100000);
      expect((await shiftRow(id)).doing, isTrue);

      await shifts.setStatus(id, ShiftStatus.planned);
      expect((await item()).qtyOnHand, 10);
      expect(await movesOf(id), isEmpty);

      await shifts.setStatus(id, ShiftStatus.done);
      expect((await item()).qtyOnHand, 7);
      final row = await shiftRow(id);
      expect(row.title, 'Bỏ Kali trắng');
      expect(row.doing, isFalse);
      final line = (await shifts.materials(id)).single;
      expect(line.unitCostSnap, 100000);
      expect(line.amount, 300000);
    });

    test('ca tương lai lưu là Chưa làm và không trừ kho', () async {
      final id =
          await shifts.create(input(day(2), status: ShiftStatus.inProgress));
      expect((await shiftRow(id)).status, ShiftStatus.planned);
      expect((await item()).qtyOnHand, 10);
    });

    test('thiếu kho → báo lỗi, không lưu nửa vời', () async {
      final id = await shifts.create(input(day(0), qty: 12));
      await expectLater(
        shifts.setStatus(id, ShiftStatus.done),
        throwsA(isA<InsufficientStockException>()),
      );
      expect((await shiftRow(id)).status, ShiftStatus.planned);
      expect((await item()).qtyOnHand, 10);
    });

    test('xóa ca đã làm → hoàn kho', () async {
      final id = await shifts.create(input(day(0), status: ShiftStatus.done));
      expect((await item()).qtyOnHand, 7);
      await shifts.delete(id);
      expect((await item()).qtyOnHand, 10);
    });

    test('ca mới sau 21h mặc định ngày mai', () {
      now = DateTime(2026, 11, 26, 21, 30);
      expect(shifts.defaultNewShiftDate(), DateTime(2026, 11, 27));
      expect(shifts.defaultNewShiftDate(diarySelectedDay: DateTime(2026, 11, 20)),
          DateTime(2026, 11, 20));
    });
  });

  group('Kho theo ca — phiếu sm_<dòng>, hoàn kho = xóa mềm', () {
    test('mỗi dòng 1 phiếu sm_<id>; về Chưa làm xóa mềm; làm lại khôi phục đúng mã',
        () async {
      final id = await shifts.create(input(day(0), status: ShiftStatus.done));
      final line = (await shifts.materials(id)).single;
      final mid = StockRepository.shiftMoveId(line.id);
      expect(mid, 'sm_${line.id}');

      Future<StockMoveRow> mv() =>
          (db.select(db.stockMoves)..where((m) => m.id.equals(mid)))
              .getSingle();
      var m = await mv();
      expect(m.type, StockMoveType.xuat);
      expect(m.source, id);
      expect(m.qty, 3);
      expect(m.unitCost, line.unitCostSnap);
      expect(Day.same(m.date, day(0)), isTrue);
      expect(m.note, 'Ca 26/11/2026');
      expect(m.deleted, isFalse);

      await shifts.setStatus(id, ShiftStatus.planned);
      m = await mv();
      expect(m.deleted, isTrue); // vẫn còn hàng để đồng bộ việc xóa
      expect((await item()).qtyOnHand, 10);

      await shifts.setStatus(id, ShiftStatus.inProgress);
      m = await mv();
      expect(m.deleted, isFalse);
      expect((await item()).qtyOnHand, 7);
      expect((await db.select(db.stockMoves).get()).length, 2); // nhập + sm_
    });

    test('sửa ca giữ mã dòng & giá chụp; dòng bỏ → hủy phiếu', () async {
      final other = await stock.createItem(
        kind: StockKind.pesticide,
        name: 'Canxi Bo',
        unit: 'chai',
        initialQty: 5,
        initialPrice: 50000,
        initialDate: day(-5),
      );
      final id = await shifts.create(ShiftInput(
        workTypes: const [WorkType.phunLa],
        date: day(0),
        status: ShiftStatus.done,
        materials: [
          MaterialInput(itemId: itemId, qty: 2),
          MaterialInput(itemId: other, qty: 1),
        ],
      ));
      final before = await shifts.materials(id);
      final kali = before.firstWhere((l) => l.itemId == itemId);

      // Giá BQ thay đổi sau khi lưu ca: dòng sửa vẫn giữ giá chụp cũ.
      await stock.addMove(
          itemId: itemId,
          type: StockMoveType.nhap,
          date: day(0),
          qty: 10,
          unitCost: 300000);

      await shifts.update(
        id,
        ShiftInput(
          workTypes: const [WorkType.phunLa],
          date: day(0),
          materials: [MaterialInput(itemId: itemId, qty: 4)],
        ),
      );
      final after = (await shifts.materials(id)).single;
      expect(after.id, kali.id);
      expect(after.qty, 4);
      expect(after.unitCostSnap, 100000);
      expect(after.amount, 400000);

      final active = await movesOf(id);
      expect(active.single.id, 'sm_${kali.id}');
      expect(active.single.qty, 4);
      expect((await stock.item(other)).qtyOnHand, 5); // Canxi Bo hoàn kho
      expect((await item()).qtyOnHand, 16); // 10 + 10 − 4
    });

    test('xóa ca → phiếu xuất xóa mềm, hoàn kho', () async {
      final id = await shifts.create(input(day(0), status: ShiftStatus.done));
      final mid = StockRepository.shiftMoveId(
          (await shifts.materials(id)).single.id);
      await shifts.delete(id);
      final m = await (db.select(db.stockMoves)..where((x) => x.id.equals(mid)))
          .getSingle();
      expect(m.deleted, isTrue);
      expect((await item()).qtyOnHand, 10);
    });

    test('không xuất vượt tồn; lượng dự kiến dùng = tổng các ca Chưa làm',
        () async {
      await shifts.create(input(day(1), qty: 4));
      await shifts.create(input(day(2), qty: 5));
      await shifts.create(input(day(0), status: ShiftStatus.done, qty: 1));
      expect((await stock.plannedUsage())[itemId], 9);
      expect((await item()).qtyOnHand, 9);

      final big = await shifts.create(input(day(0), qty: 9.5));
      await expectLater(shifts.setStatus(big, ShiftStatus.done),
          throwsA(isA<InsufficientStockException>()));
      expect((await item()).qtyOnHand, 9);
    });
  });

  group('Chuỗi ca dài ngày', () {
    Future<List<ShiftRow>> chainOf(String firstId) => shifts.members(firstId);

    test('tạo 3 ngày từ hôm qua: chuỗi ser, trạng thái theo ngày, kho trừ từng ca',
        () async {
      final first = await shifts.create(
          input(day(-1), days: 3, status: ShiftStatus.inProgress, qty: 2));
      final c = await chainOf(first);
      expect(c.length, 3);
      expect([for (final s in c) s.ser!['i']], [1, 2, 3]);
      expect(c.every((s) => s.ser!['id'] == first && s.ser!['n'] == 3), isTrue);
      expect(c.every((s) => s.endDate == null), isTrue);
      expect([for (final s in c) s.status],
          [ShiftStatus.done, ShiftStatus.inProgress, ShiftStatus.planned]);
      // Mỗi ca có phân thuốc + công riêng; ca 1 và ca 2 đã trừ kho.
      for (final s in c) {
        expect((await shifts.materials(s.id)).single.qty, 2);
        expect((await shifts.labor(s.id)).length, 1);
      }
      expect((await item()).qtyOnHand, 6);
      expect(await movesOf(c[2].id), isEmpty);
    });

    test('nhắc ke_hoach rm_<id>_plan: chờ khi Chưa làm/Đang làm, xong khi Đã làm',
        () async {
      final id = await shifts.create(input(day(0)));
      Future<ReminderRow> plan() => (db.select(db.reminders)
            ..where((r) => r.id.equals(ShiftRepository.planId(id))))
          .getSingle();
      expect((await plan()).type, ReminderType.keHoach);
      expect((await plan()).status, ReminderStatus.cho);
      expect((await plan()).content, 'Làm: Bỏ Kali trắng');

      await shifts.setStatus(id, ShiftStatus.inProgress);
      expect((await plan()).status, ReminderStatus.cho);
      await shifts.setStatus(id, ShiftStatus.done);
      expect((await plan()).status, ReminderStatus.xong);
      await shifts.setStatus(id, ShiftStatus.planned);
      expect((await plan()).status, ReminderStatus.cho);
    });

    test('ca thứ 2 chỉ dùng phần còn lại, không pha thêm → không trừ kho',
        () async {
      final first =
          await shifts.create(input(day(0), days: 2, qty: 2));
      final second = (await chainOf(first))[1];
      now = DateTime(2026, 11, 27, 8);
      await shifts.setSeriesOptions(second.id, useLeft: true, more: false);
      await shifts.setStatus(second.id, ShiftStatus.inProgress);
      expect(await movesOf(second.id), isEmpty);
      expect((await item()).qtyOnHand, 10);
      // Thống kê: ca dùng lại không tính tiền / lượng dùng lần nữa.
      final q = FarmQueries(db);
      final facts = await q.watchCostFacts().first;
      expect(
          facts.where(
              (f) => f.shiftId == second.id && f.bucket != CostBucket.labor),
          isEmpty);
      final sh = (await q.watchShifts().first)
          .firstWhere((s) => s.id == second.id);
      expect(sh.materialCost, 0);

      await shifts.setSeriesOptions(second.id, more: true);
      expect((await movesOf(second.id)).single.qty, 2);
      expect((await item()).qtyOnHand, 8);
    });

    test('Làm tiếp (thuốc dư): ca 1 ngày thành chuỗi, ca mới không trừ kho',
        () async {
      final first =
          await shifts.create(input(day(0), status: ShiftStatus.done, qty: 2));
      expect((await item()).qtyOnHand, 8);
      final second = await shifts.continueLeftover(first);
      final c = await chainOf(first);
      expect([for (final s in c) s.id], [first, second]);
      expect([for (final s in c) s.ser!['i']], [1, 2]);
      expect(c.every((s) => s.ser!['n'] == 2), isTrue);
      expect(c[1].date, day(1));
      expect(c[1].ser!['useLeft'], isTrue);
      expect(c[1].ser!['more'], isFalse);
      expect((await shifts.labor(second)).length, 1);
      // Hôm sau làm xong: không trừ thêm kho, không tính trùng chi phí.
      now = DateTime(2026, 11, 27, 8);
      await shifts.setStatus(second, ShiftStatus.done);
      expect(await movesOf(second), isEmpty);
      expect((await item()).qtyOnHand, 8);
      final facts = await FarmQueries(db).watchCostFacts().first;
      expect(
          facts.where((f) => f.shiftId == second && f.bucket != CostBucket.labor),
          isEmpty);
      // Còn dư nữa: nối tiếp từ ca cuối; ca giữa không làm tiếp được.
      final third = await shifts.continueLeftover(second);
      final c3 = await chainOf(first);
      expect([for (final s in c3) s.id], [first, second, third]);
      expect(c3.every((s) => s.ser!['n'] == 3), isTrue);
      await expectLater(shifts.continueLeftover(first),
          throwsA(isA<ShiftRuleException>()));
      await expectLater(shifts.continueLeftover(third, date: day(1)),
          throwsA(isA<ShiftRuleException>()));
    });

    test('Kết thúc sớm: đã trừ kho, bỏ các ca Chưa làm phía sau', () async {
      final first = await shifts.create(
          input(day(0), days: 4, status: ShiftStatus.inProgress, qty: 1));
      await shifts.setStatus(first, ShiftStatus.endedEarly);
      final c = await chainOf(first);
      expect(c.length, 1);
      expect(c.single.status, ShiftStatus.endedEarly);
      expect(c.single.som, isTrue);
      expect((await item()).qtyOnHand, 9);
      final lines = await db.select(db.shiftItems).get();
      expect(lines.where((l) => !l.deleted).length, 1);
      expect(lines.where((l) => l.deleted).length, 3); // xóa mềm
      expect(
          (await db.select(db.reminders).get())
              .where((r) => r.fromShiftId != first && !r.deleted),
          isEmpty);
    });

    test('Chưa làm hôm nay: dời ca này + các ca sau trong chuỗi 1 ngày',
        () async {
      final first = await shifts.create(
          input(day(0), days: 3, status: ShiftStatus.inProgress, qty: 1));
      expect((await item()).qtyOnHand, 9);
      await shifts.slip(first);
      final c = await chainOf(first);
      expect([for (final s in c) Day.diff(day(0), s.date)], [1, 2, 3]);
      expect(c.every((s) => s.status == ShiftStatus.planned), isTrue);
      expect((await item()).qtyOnHand, 10); // hoàn kho
      final plan = await (db.select(db.reminders)
            ..where((r) => r.id.equals(ShiftRepository.planId(first))))
          .getSingle();
      expect(Day.same(plan.dueDate!, day(1)), isTrue);
    });

    test('Quá hạn → Dời sang hôm nay: dời cả các ca Chưa làm phía sau',
        () async {
      final d0 = day(0);
      final first = await shifts.create(input(d0, days: 3, qty: 1));
      // 3 ngày sau mở app: ca 1 quá hạn 3 ngày, ca 2-3 cũng đã qua.
      now = now.add(const Duration(days: 3));
      final today = Day.of(now);
      await shifts.moveToToday(first);
      final c = await chainOf(first);
      expect([for (final s in c) Day.diff(today, s.date)], [0, 1, 2]);
      expect(c.every((s) => s.status == ShiftStatus.planned), isTrue);
      expect(Day.diff(d0, c.first.date), 3);
    });

    test('sửa 1 ca: áp dụng cho các ca Chưa làm phía sau (trừ số lượng thuốc)',
        () async {
      final first = await shifts.create(input(day(0), days: 3, qty: 2));
      await shifts.update(
        first,
        ShiftInput(
          workTypes: const [WorkType.boPhan],
          date: day(0),
          note: 'Bón quanh tán',
          materials: [MaterialInput(itemId: itemId, qty: 1)],
          labor: const [
            LaborInput(worker: 'Chị Năm', unitPrice: 250000),
          ],
        ),
        applyToLater: true,
      );
      final c = await chainOf(first);
      expect(c.every((s) => s.note == 'Bón quanh tán'), isTrue);
      expect((await shifts.materials(c[0].id)).single.qty, 1);
      expect((await shifts.materials(c[1].id)).single.qty, 2);
      expect((await shifts.labor(c[2].id)).single.worker, 'Chị Năm');
      expect(c[1].ser!['i'], 2); // vẫn giữ vị trí trong chuỗi
    });

    /// Máy đã chốt ngày trước đó (máy mới cài thì lần đầu không dời ca cũ).
    Future<void> rolledOn(String ymd) => db.into(db.settings).insertOnConflictUpdate(
        SettingsCompanion.insert(
            id: ShiftRepository.lastRolloverKey, value: '"$ymd"'));

    test('ca Đã làm mà nhắc ca dự kiến vẫn chờ → khớp lại thành xong', () async {
      final id = await shifts.create(input(day(0)));
      // Trạng thái trên máy là Đã làm nhưng nhắc vẫn "chờ" (dữ liệu lệch).
      await (db.update(db.shifts)..where((s) => s.id.equals(id)))
          .write(ShiftRepository.statusFields(ShiftStatus.done));
      expect(await shifts.reconcilePlans(), 1);
      final plan = await (db.select(db.reminders)
            ..where((r) => r.id.equals(ShiftRepository.planId(id))))
          .getSingle();
      expect(plan.status, ReminderStatus.xong);
      expect(await shifts.reconcilePlans(), 0);
    });

    test('máy mới kết nối: lần chốt đầu không dời ca cũ vừa tải về', () async {
      final d0 = day(0);
      final id = await shifts.create(input(d0));
      now = DateTime(2026, 11, 28, 9);
      expect(await shifts.runDailyRollover(), 0);
      expect(Day.same((await shiftRow(id)).date, d0), isTrue);
    });

    test('23h: dời ca quá hạn kéo theo chuỗi, nhắc dời theo', () async {
      await rolledOn('2026-11-25');
      final first = await shifts.create(input(day(0), days: 3, qty: 1));
      now = DateTime(2026, 11, 27, 23, 10); // ca 26/11 bị lỡ, khép sổ 27/11
      expect(await shifts.runDailyRollover(), 3);
      final c = await shifts.members(first);
      expect([for (final s in c) s.date.day], [28, 29, 30]);
      final plans = await (db.select(db.reminders)
            ..where((r) => r.type.equals(ReminderType.keHoach)))
          .get();
      expect({for (final r in plans) r.dueDate!.day}, {28, 29, 30});
    });

    test('ca tương lai lỡ Đang làm (dữ liệu cũ) → Chưa làm và hoàn kho',
        () async {
      final id = await shifts
          .create(input(day(0), status: ShiftStatus.inProgress, qty: 2));
      expect((await item()).qtyOnHand, 8);
      // Giả lập dữ liệu cũ: ca Đang làm nằm ở ngày mai.
      await (db.update(db.shifts)..where((s) => s.id.equals(id)))
          .write(ShiftsCompanion(date: Value(day(1))));
      // Lần đầu: chốt ngày + sửa ca tương lai.
      expect(await shifts.runDailyRollover(), 1);
      expect((await item()).qtyOnHand, 10);
      expect(await shifts.runDailyRollover(), 0);
      // Lỡ bị đặt lại Đang làm: lần mở app sau (đã chốt ngày) vẫn sửa.
      await (db.update(db.shifts)..where((s) => s.id.equals(id)))
          .write(ShiftRepository.statusFields(ShiftStatus.inProgress));
      expect(await shifts.runDailyRollover(), 1);
      final row = await shiftRow(id);
      expect(row.status, ShiftStatus.planned);
      expect(row.doing, isFalse);
      expect(await movesOf(id), isEmpty);
      expect((await item()).qtyOnHand, 10);
    });

    test('23h: Đang làm → Đã làm, Chưa làm dời sang mai; chạy lại không làm gì',
        () async {
      await rolledOn('2026-11-25');
      final single = await shifts.create(input(day(0)));
      final doing = await shifts
          .create(input(day(0), status: ShiftStatus.inProgress, qty: 1));
      expect((await item()).qtyOnHand, 9);

      now = DateTime(2026, 11, 26, 23, 1);
      expect(await shifts.runDailyRollover(), 2);
      expect(Day.same((await shiftRow(single)).date, day(1)), isTrue);
      expect((await shiftRow(doing)).status, ShiftStatus.done);
      expect((await item()).qtyOnHand, 9);
      expect(await shifts.runDailyRollover(), 0);
    });
  });

  group('Hoàn tác / Làm lại', () {
    test('hoàn tác trả lại cả trạng thái ca lẫn tồn kho; làm lại áp dụng lại',
        () async {
      final id = await shifts.create(input(day(0)));
      await shifts.setStatus(id, ShiftStatus.inProgress);
      expect((await item()).qtyOnHand, 7);

      expect(await undo.undo(), contains('Đang làm'));
      expect((await shiftRow(id)).status, ShiftStatus.planned);
      expect((await item()).qtyOnHand, 10);
      expect(await movesOf(id), isEmpty);

      expect(await undo.redo(), contains('Đang làm'));
      expect((await shiftRow(id)).status, ShiftStatus.inProgress);
      expect((await item()).qtyOnHand, 7);
    });

    test('hoàn tác thao tác tạo ca → ca bị xóa mềm; thao tác mới xóa ngăn Làm lại',
        () async {
      final id = await shifts.create(input(day(0)));
      await undo.undo();
      final row = await shiftRow(id);
      expect(row.deleted, isTrue);
      expect(row.syncedAt, isNull);
      expect(await shifts.materials(id), isEmpty);
      expect(
          (await db.select(db.shiftItems).get()).every((l) => l.deleted), isTrue);
      expect(
          (await db.select(db.outbox).get()).any((o) => o.rowId == id), isTrue);

      final state1 = await undo.watchState().first;
      expect(state1.canRedo, isTrue);

      await shifts.create(input(day(0)));
      final state2 = await undo.watchState().first;
      expect(state2.canRedo, isFalse);
      expect(state2.canUndo, isTrue);
    });

    test('máy khác sửa ca sau bước đó → chặn Hoàn tác, không ghi đè',
        () async {
      final id = await shifts.create(input(day(0)));
      await shifts.setStatus(id, ShiftStatus.done);
      // Mô phỏng đồng bộ: máy khác đổi tên ca (ghi thẳng, không qua Hoàn tác).
      await (db.update(db.shifts)..where((s) => s.id.equals(id))).write(
          ShiftsCompanion(
              title: const Value('Sửa từ máy khác'),
              updatedAt: Value(DateTime(2030))));
      await expectLater(undo.undo(), throwsA(isA<UndoBlockedException>()));
      final row = await shiftRow(id);
      expect(row.status, ShiftStatus.done);
      expect(row.title, 'Sửa từ máy khác');
      // Bước bị khóa (cùng các bước cũ hơn): nút Hoàn tác tắt.
      expect((await undo.watchState().first).canUndo, isFalse);
    });

    test('đẩy lên Sheets (chỉ đổi synced_at) vẫn Hoàn tác được', () async {
      final id = await shifts.create(input(day(0)));
      await shifts.setStatus(id, ShiftStatus.done);
      await (db.update(db.shifts)..where((s) => s.id.equals(id)))
          .write(ShiftsCompanion(syncedAt: Value(DateTime(2030))));
      expect(await undo.undo(), isNotNull);
      expect((await shiftRow(id)).status, ShiftStatus.planned);
    });

    test('khớp trạng thái / hoàn kho là việc hệ thống: không thành bước Hoàn tác',
        () async {
      final id = await shifts.create(input(day(0)));
      final before = (await db.select(db.undoSteps).get()).length;
      await (db.update(db.shifts)..where((s) => s.id.equals(id)))
          .write(ShiftRepository.statusFields(ShiftStatus.done));
      expect(await shifts.reconcilePlans(), 1);
      expect((await db.select(db.undoSteps).get()).length, before);
      expect(
          (await db.select(db.outbox).get())
              .any((o) => o.rowId == ShiftRepository.planId(id)),
          isTrue);
    });

    test('mỗi thao tác lưu = 1 bước (tạo chuỗi / Kết thúc sớm cũng 1 bước)',
        () async {
      final before = (await db.select(db.undoSteps).get()).length;
      final first = await shifts.create(
          input(day(0), days: 3, status: ShiftStatus.inProgress, qty: 1));
      expect((await db.select(db.undoSteps).get()).length, before + 1);

      await shifts.setStatus(first, ShiftStatus.endedEarly);
      expect((await db.select(db.undoSteps).get()).length, before + 2);
      expect((await shifts.members(first)).length, 1);

      await undo.undo();
      final c = await shifts.members(first);
      expect(c.length, 3);
      expect(c.first.status, ShiftStatus.inProgress);
      expect((await shifts.materials(c[2].id)).length, 1);

      await undo.undo();
      expect(await shifts.members(first), isEmpty);
      expect((await item()).qtyOnHand, 10);
    });
  });

  group('Xóa mềm + Hoàn tác', () {
    test('xóa ca: ca, dòng vật tư, công, nhắc, phiếu kho đều xóa mềm; '
        'Hoàn tác khôi phục đủ, Làm lại xóa lại', () async {
      // Chưa làm → Đã làm: có cả nhắc ke_hoach (đã xong) lẫn phiếu kho.
      final id = await shifts.create(input(day(0)));
      await shifts.setStatus(id, ShiftStatus.done);
      final line = (await shifts.materials(id)).single;
      final lab = (await shifts.labor(id)).single;
      expect((await item()).qtyOnHand, 7);

      await shifts.delete(id);
      Future<bool> del<T extends Table, D>(
              TableInfo<T, D> t, String key) async =>
          (await db
                  .customSelect(
                      'SELECT deleted FROM ${t.actualTableName} WHERE id = ?',
                      variables: [Variable(key)])
                  .getSingle())
              .read<bool>('deleted');
      expect(await del(db.shifts, id), isTrue);
      expect(await del(db.shiftItems, line.id), isTrue);
      expect(await del(db.labor, lab.id), isTrue);
      expect(await del(db.reminders, ShiftRepository.planId(id)), isTrue);
      expect(await del(db.stockMoves, 'sm_${line.id}'), isTrue);
      expect((await item()).qtyOnHand, 10);
      // Ca đã xóa không thao tác được nữa.
      await expectLater(shifts.setStatus(id, ShiftStatus.planned),
          throwsA(isA<ShiftRuleException>()));

      await undo.undo();
      expect(await del(db.shifts, id), isFalse);
      expect(await del(db.shiftItems, line.id), isFalse);
      expect(await del(db.labor, lab.id), isFalse);
      expect(await del(db.stockMoves, 'sm_${line.id}'), isFalse);
      expect((await item()).qtyOnHand, 7);

      await undo.redo();
      expect(await del(db.shifts, id), isTrue);
      expect((await item()).qtyOnHand, 10);
    });

    test('mọi lần ghi / Hoàn tác: updatedAt mới, syncedAt = null, vào outbox',
        () async {
      final id = await shifts.create(input(day(0)));
      // Giả lập đã đồng bộ.
      final synced = DateTime(2026, 11, 26, 9);
      await (db.update(db.shifts)..where((s) => s.id.equals(id))).write(
          ShiftsCompanion(syncedAt: Value(synced), updatedAt: Value(synced)));
      await db.delete(db.outbox).go();

      await shifts.setStatus(id, ShiftStatus.inProgress);
      var row = await shiftRow(id);
      expect(row.syncedAt, isNull);
      expect(row.updatedAt.isAfter(synced), isTrue);

      await (db.update(db.shifts)..where((s) => s.id.equals(id)))
          .write(ShiftsCompanion(syncedAt: Value(synced)));
      await db.delete(db.outbox).go();
      await undo.undo(); // khôi phục bản cũ nhưng là thay đổi MỚI
      row = await shiftRow(id);
      expect(row.status, ShiftStatus.planned);
      expect(row.syncedAt, isNull);
      expect(row.updatedAt.isAfter(synced), isTrue);
      expect((await db.select(db.outbox).get()).map((o) => o.rowId),
          contains(id));
    });

    test('cài đặt: xóa = xóa mềm, đặt lại thì hiện lại', () async {
      final s = SettingsRepository(db);
      await s.set('garden.name', 'Vườn nhà');
      await s.set('garden.name', null);
      expect(await s.get<String>('garden.name'), isNull);
      final row = await (db.select(db.settings)
            ..where((x) => x.id.equals('garden.name')))
          .getSingle();
      expect(row.deleted, isTrue);
      await s.set('garden.name', 'Vườn mới');
      expect(await s.get<String>('garden.name'), 'Vườn mới');
    });
  });

  test('sửa lỗi cũ: ca dự kiến lỡ bị trừ kho được hoàn lại', () async {
    final id = await shifts.create(input(day(1)));
    // Giả lập dữ liệu cũ: phiếu xuất gắn với ca dự kiến.
    await db.into(db.stockMoves).insert(StockMovesCompanion.insert(
          id: 'legacy',
          itemId: itemId,
          date: day(1),
          type: StockMoveType.xuat,
          qty: 3,
          source: Value(id),
        ));
    expect(await shifts.repairStock(), 1);
    expect(await movesOf(id), isEmpty);
    expect((await item()).qtyOnHand, 10);
    expect(ShiftRules.closingHour, 23);
  });
}
