// Mô phỏng nhiều máy (S24, iPhone web, Tab S9) dùng chung MỘT Google Sheet:
// mọi thao tác trên máy nào cũng phải ra cùng một dữ liệu ở mọi máy.
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/shift_repository.dart';
import 'package:farm_diary/data/repositories/stock_repository.dart';
import 'package:farm_diary/data/repositories/undo_repository.dart';
import 'package:farm_diary/data/sync/sync_engine.dart';
import 'package:farm_diary/data/sync/sync_transport.dart';
import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/models/stock_item.dart';
import 'package:farm_diary/domain/services/day.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sheet giả (Apps Script 1.15.0): last-write-wins theo updatedAt.
class SheetServer implements SyncTransport {
  final tables = <String, Map<String, Map<String, Object?>>>{};

  @override
  Future<Map<String, Object?>> call(String action,
      [Map<String, Object?> body = const {}]) async {
    switch (action) {
      case 'push':
        final ops = (body['ops'] as List).cast<Map<String, Object?>>();
        final stale = <Map<String, Object?>>[];
        for (final op in ops) {
          final t = tables.putIfAbsent('${op['table']}', () => {});
          final rec = (op['record'] as Map).cast<String, Object?>();
          final old = t['${rec['id']}'];
          if (old != null &&
              (old['updatedAt'] as int) > (rec['updatedAt'] as int)) {
            stale.add({'table': op['table'], 'record': old});
          } else {
            // Sheet ghi thêm "giờ server" làm mốc tải.
            t['${rec['id']}'] = {...rec, '_srv': _tick++};
          }
        }
        return {'applied': ops.length - stale.length, 'stale': stale, 'rejected': []};
      case 'pull':
        final since = (body['since'] as num).toInt();
        final out = <String, List<Map<String, Object?>>>{};
        var cursor = since;
        tables.forEach((table, rows) {
          for (final r in rows.values) {
            final at = r['_srv'] as int;
            if (at > since) {
              (out[table] ??= []).add({...r}..remove('_srv'));
              if (at > cursor) cursor = at;
            }
          }
        });
        return {'tables': out, 'cursor': cursor, 'version': '1.15.0'};
    }
    throw SyncException('action lạ $action');
  }

  int _tick = 1;
}

class Device {
  Device(this.name, SheetServer server, DateTime Function() clock)
      : db = AppDatabase(NativeDatabase.memory()) {
    undo = UndoRepository(db);
    stock = StockRepository(db, undo);
    shifts = ShiftRepository(db, undo, stock, clock: clock);
    engine = SyncEngine(db: db, transport: server);
  }

  final String name;
  final AppDatabase db;
  late final UndoRepository undo;
  late final StockRepository stock;
  late final ShiftRepository shifts;
  late final SyncEngine engine;

  /// Đồng bộ như app: đẩy + tải, rồi việc bảo trì sau đồng bộ.
  Future<SyncReport> sync() async {
    // Mốc updatedAt theo mili-giây: tách các thao tác giữa các máy.
    await Future<void>.delayed(const Duration(milliseconds: 3));
    final r = await engine.sync(pushImages: false);
    expect(r.clean, isTrue, reason: '$name: ${r.summary}');
    await shifts.reconcilePlans();
    await shifts.repairStock();
    return r;
  }

  /// Ảnh chụp ca (đủ để so giữa các máy).
  Future<Map<String, String>> shiftsView() async => {
        for (final s in await db.select(db.shifts).get())
          s.id: '${Day.of(s.date).toIso8601String().substring(0, 10)} '
              '${s.status.name} del=${s.deleted} "${s.title}"',
      };

  Future<Map<String, String>> remindersView() async => {
        for (final r in await db.select(db.reminders).get())
          r.id: '${r.status.name} del=${r.deleted} ${r.dueDate}',
      };

  Future<Map<String, double>> stockView() async => {
        for (final i in await db.select(db.items).get()) i.id: i.qtyOnHand,
      };

  Future<ShiftRow> shift(String id) => shifts.shift(id);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late SheetServer sheet;
  late DateTime now;
  late Device phone, web, tablet;
  late String itemId;

  DateTime day(int offset) => Day.add(Day.of(now), offset);

  ShiftInput input(DateTime date,
          {int days = 1, ShiftStatus status = ShiftStatus.planned}) =>
      ShiftInput(
        workTypes: const [WorkType.phunLa],
        date: date,
        days: days,
        status: status,
        materials: [MaterialInput(itemId: itemId, qty: 1)],
        labor: const [LaborInput(worker: 'Anh Tư', unitPrice: 300000)],
      );

  /// Mọi máy đồng bộ (2 vòng để ai cũng nhận đủ), rồi so dữ liệu.
  Future<void> expectSame() async {
    for (var round = 0; round < 2; round++) {
      for (final d in [phone, web, tablet]) {
        await d.sync();
      }
    }
    final a = await phone.shiftsView();
    expect(await web.shiftsView(), a, reason: 'web ≠ S24');
    expect(await tablet.shiftsView(), a, reason: 'tablet ≠ S24');
    final r = await phone.remindersView();
    expect(await web.remindersView(), r);
    expect(await tablet.remindersView(), r);
    final s = await phone.stockView();
    expect(await web.stockView(), s);
    expect(await tablet.stockView(), s);
    for (final d in [phone, web, tablet]) {
      final k = await d.engine.check();
      expect(k.ok, isTrue,
          reason: '${d.name} lệch Sheet: ${k.byTable} ${k.diff}');
    }
  }

  setUp(() async {
    now = DateTime(2026, 12, 8, 9);
    sheet = SheetServer();
    phone = Device('S24', sheet, () => now);
    web = Device('iPhone web', sheet, () => now);
    tablet = Device('Tab S9', sheet, () => now);
    itemId = await phone.stock.createItem(
      kind: StockKind.pesticide,
      name: 'Concept 500EC',
      unit: 'chai',
      initialQty: 20,
      initialPrice: 150000,
      initialDate: day(-30),
    );
    await phone.sync();
    await web.sync();
    await tablet.sync();
  });

  tearDown(() async {
    for (final d in [phone, web, tablet]) {
      await d.db.close();
    }
  });

  test('tạo ca ngắn + ca dài trên S24 → máy khác giống hệt', () async {
    await phone.shifts.create(input(day(0)));
    await phone.shifts.create(input(day(-1), days: 3, status: ShiftStatus.done));
    await expectSame();
    expect((await tablet.shiftsView()).length, 4);
  });

  test('nhập ngoài vườn trên iPhone web → Tablet ở nhà thấy đủ, đúng trạng thái',
      () async {
    final id = await web.shifts.create(input(day(0)));
    await web.sync();
    await web.shifts.setStatus(id, ShiftStatus.done);
    await expectSame();
    expect((await tablet.shift(id)).status, ShiftStatus.done);
    expect((await phone.stockView())[itemId], 19);
  });

  test('ca quá khứ Chưa làm vẫn là Chưa làm trên máy mới (không thành Đã làm, '
      'không tự dời sang hôm nay)', () async {
    final late_ = await phone.shifts.create(input(day(-3)));
    final done = await phone.shifts.create(input(day(-2)));
    await phone.shifts.setStatus(done, ShiftStatus.done);
    await phone.sync();

    final fresh = Device('máy mới', sheet, () => now);
    addTearDown(fresh.db.close);
    await fresh.sync();
    expect((await fresh.shift(late_)).status, ShiftStatus.planned);
    expect(Day.same((await fresh.shift(late_)).date, day(-3)), isTrue);
    expect((await fresh.shift(done)).status, ShiftStatus.done);
    expect(await fresh.shiftsView(), await phone.shiftsView());
  });

  test('sang ngày mới: không máy nào tự dời ca; dời tay trên Tablet → mọi máy theo',
      () async {
    final first = await phone.shifts.create(input(day(0), days: 3));
    await expectSame();
    final before = await phone.shiftsView();

    now = now.add(const Duration(days: 2)); // ca 1-2 quá hạn
    await expectSame();
    expect(await phone.shiftsView(), before, reason: 'không được tự dời');

    await tablet.shifts.moveToToday(first);
    await expectSame();
    final chain = await phone.shifts.members(first);
    expect([for (final s in chain) Day.diff(day(0), s.date)], [0, 1, 2]);
  });

  test('sửa trên 2 máy: bản sửa sau cùng thắng ở mọi máy', () async {
    final id = await phone.shifts.create(input(day(0)));
    await expectSame();
    await phone.shifts.setStatus(id, ShiftStatus.inProgress);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await tablet.shifts.setStatus(id, ShiftStatus.done);
    await expectSame();
    expect((await phone.shift(id)).status, ShiftStatus.done);
  });

  test('xóa ca trên Tablet → mọi máy xóa, kho hoàn lại', () async {
    final id = await phone.shifts.create(input(day(0), status: ShiftStatus.done));
    await expectSame();
    expect((await web.stockView())[itemId], 19);
    await tablet.shifts.delete(id);
    await expectSame();
    expect((await phone.shift(id)).deleted, isTrue);
    expect((await web.stockView())[itemId], 20);
  });

  test('Hoàn tác trên S24 sau khi Tablet đã sửa ca → bị chặn, không ghi đè',
      () async {
    final id = await phone.shifts.create(input(day(0)));
    await phone.shifts.setStatus(id, ShiftStatus.done);
    await expectSame();
    await tablet.shifts.setStatus(id, ShiftStatus.planned);
    await expectSame();
    await expectLater(phone.undo.undo(), throwsA(isA<UndoBlockedException>()));
    await expectSame();
    expect((await web.shift(id)).status, ShiftStatus.planned);
  });

  test('Hoàn tác ngay trên cùng máy (chưa ai sửa) → mọi máy theo', () async {
    final id = await phone.shifts.create(input(day(0)));
    await phone.sync();
    await phone.shifts.setStatus(id, ShiftStatus.done);
    await phone.sync();
    expect(await phone.undo.undo(), isNotNull);
    await expectSame();
    expect((await tablet.shift(id)).status, ShiftStatus.planned);
  });
}
