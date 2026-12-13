import 'dart:math';

import 'package:drift/drift.dart';

import '../../domain/models/farm_enums.dart';
import '../../domain/models/shift.dart';
import '../../domain/models/stock_item.dart';
import '../../domain/services/day.dart';
import '../local/app_database.dart';
import '../local/id_gen.dart';
import '../repositories/settings_repository.dart';
import '../repositories/shift_repository.dart';
import '../repositories/stock_repository.dart';
import '../repositories/undo_repository.dart';

/// Nạp dữ liệu mẫu để thử giao diện. Ghi qua đúng repository (quy tắc kho /
/// ca vẫn áp dụng) và gộp thành MỘT bước Hoàn tác "Nạp dữ liệu mẫu".
class DemoSeeder {
  DemoSeeder({
    required this.db,
    required this.undo,
    required this.stock,
    required this.shifts,
    this.settings,
    DateTime Function()? clock,
    int seed = 7,
  })  : _clock = clock ?? DateTime.now,
        _rnd = Random(seed);

  final AppDatabase db;
  final UndoRepository undo;
  final StockRepository stock;
  final ShiftRepository shifts;
  final SettingsRepository? settings;
  final DateTime Function() _clock;
  final Random _rnd;

  static const _workers = ['Anh Tư', 'Chị Năm', 'Anh Sáu', 'Cô Bảy', 'Út Hiền'];
  static const _tasks = ['Bỏ phân', 'Phun thuốc', 'Tưới', 'Đánh cỏ', 'Cột trái'];

  /// Khóa lưu (chỉ trên máy) danh sách hàng do dữ liệu mẫu tạo ra.
  static const idsKey = 'ui.demoIds';

  Future<void> run() async {
    final before = await _snapshot();
    await undo.record('Nạp dữ liệu mẫu', (w) async {
      final today = Day.of(_clock());
      final plots = await _plots(w);
      final items = await _stock(today);
      await _shifts(today, plots, items);
      await _expenses(w, today);
      await _payments(w, today);
    });
    // Mọi hàng mới sau khi nạp = dữ liệu mẫu (để "Xóa dữ liệu mẫu" chỉ xóa đúng chúng).
    final after = await _snapshot();
    final mine = await _loadIds();
    for (final e in after.entries) {
      final fresh = e.value.difference(before[e.key] ?? const {});
      if (fresh.isNotEmpty) {
        mine[e.key] = {...?mine[e.key], ...fresh};
      }
    }
    await _saveIds(mine);
  }

  /// Còn dữ liệu mẫu chưa xóa không.
  Future<int> countDemoRows() async {
    final mine = await _loadIds();
    final live = await _snapshot();
    var n = 0;
    for (final e in mine.entries) {
      n += e.value.intersection(live[e.key] ?? const {}).length;
    }
    return n;
  }

  /// Xóa (mềm) đúng các hàng dữ liệu mẫu, gộp 1 bước Hoàn tác. Trả số hàng đã xóa.
  Future<int> clear() async {
    final mine = await _loadIds();
    final live = await _snapshot();
    final tables = {for (final t in db.allTables) t.actualTableName: t};
    var n = 0;
    await undo.record('Xóa dữ liệu mẫu', (w) async {
      for (final e in mine.entries) {
        final table = tables[e.key];
        if (table == null) continue;
        for (final id in e.value.intersection(live[e.key] ?? const {})) {
          await w.deleteAny(table, id);
          n++;
        }
      }
    });
    await _saveIds({});
    return n;
  }

  Future<Map<String, Set<String>>> _snapshot() async {
    final out = <String, Set<String>>{};
    for (final t in db.allTables) {
      final name = t.actualTableName;
      if (!AppDatabase.syncedTables.contains(name)) continue;
      final rows = await db
          .customSelect('SELECT "id" FROM "$name" WHERE "deleted" = 0')
          .get();
      out[name] = {for (final r in rows) r.read<String>('id')};
    }
    return out;
  }

  Future<Map<String, Set<String>>> _loadIds() async {
    final raw = await settings?.get<Map>(idsKey);
    return {
      for (final e in (raw ?? const {}).entries)
        '${e.key}': {for (final i in (e.value as List)) '$i'},
    };
  }

  Future<void> _saveIds(Map<String, Set<String>> m) async => settings?.set(
        idsKey,
        m.isEmpty ? null : {for (final e in m.entries) e.key: e.value.toList()},
      );

  Future<List<String>> _plots(UndoWriter w) async {
    final ids = <String>[];
    for (final (name, trees) in [
      ('Lô A', 120),
      ('Lô B', 95),
      ('Lô C', 140),
      ('Lô D', 60),
    ]) {
      final id = IdGen.next();
      await w.upsert(
        db.plots,
        id,
        PlotsCompanion.insert(
          id: id,
          name: name,
          treeCount: Value(trees),
          areaHa: Value(trees / 100),
        ),
      );
      ids.add(id);
    }
    return ids;
  }

  Future<Map<String, String>> _stock(DateTime today) async {
    const pesticides = [
      ('NPK 20-20-15', 'Phân bón gốc', 'bao'),
      ('Kali trắng', 'Phân bón gốc', 'bao'),
      ('MKP 0-52-34', 'Phân bón gốc', 'kg'),
      ('Canxi Bo', 'Phân bón lá', 'chai'),
      ('Amino Acid', 'Phân bón lá', 'chai'),
      ('Ridomil Gold', 'Thuốc BVTV', 'gói'),
      ('Aliette', 'Thuốc BVTV', 'gói'),
      ('Abamectin', 'Thuốc BVTV', 'chai'),
      ('Paclobutrazol', 'Điều hòa sinh trưởng', 'kg'),
      ('Trichoderma', 'Chế phẩm sinh học', 'kg'),
    ];
    const supplies = [
      ('Dây treo trái', 'Dụng cụ', 'cuộn'),
      ('Ống tưới 27', 'Tưới', 'm'),
      ('Béc tưới', 'Tưới', 'cái'),
      ('Bao trái', 'Dụng cụ', 'cái'),
      ('Dầu máy', 'Nhiên liệu', 'lít'),
      ('Găng tay', 'Bảo hộ', 'đôi'),
    ];
    final ids = <String, String>{};
    Future<void> add(StockKind kind, (String, String, String) e) async {
      final (name, group, unit) = e;
      final price = (_rnd.nextInt(40) + 5) * 10000.0;
      final id = await stock.createItem(
        kind: kind,
        name: name,
        unit: unit,
        groupName: group,
        minStock: 3,
        initialQty: (_rnd.nextInt(20) + 15).toDouble(),
        initialPrice: price,
        initialDate: Day.add(today, -60),
      );
      // Một lần nhập thêm giá khác → minh họa bình quân gia quyền.
      await stock.addMove(
        itemId: id,
        type: StockMoveType.nhap,
        date: Day.add(today, -20),
        qty: (_rnd.nextInt(10) + 5).toDouble(),
        unitCost: (price * (0.9 + _rnd.nextDouble() * 0.3)).roundToDouble(),
      );
      ids[name] = id;
    }

    for (final e in pesticides) {
      await add(StockKind.pesticide, e);
    }
    for (final e in supplies) {
      await add(StockKind.supply, e);
    }
    return ids;
  }

  List<Object?> _images(DateTime date) => [
        for (var i = 0; i < _rnd.nextInt(3); i++)
          {
            'id': IdGen.next(),
            'shotDate': date.toIso8601String().substring(0, 10),
            'ts': date.millisecondsSinceEpoch + i,
            'fileId': '',
            'thumbId': '',
          },
      ];

  Future<void> _shifts(
    DateTime today,
    List<String> plots,
    Map<String, String> items,
  ) async {
    const byWork = <WorkType, List<String>>{
      WorkType.boPhan: ['NPK 20-20-15', 'Kali trắng', 'MKP 0-52-34'],
      WorkType.phunLa: ['Canxi Bo', 'Amino Acid', 'Ridomil Gold', 'Abamectin'],
      WorkType.tuoiPhan: ['Trichoderma'],
      WorkType.cotTrai: ['Dây treo trái'],
    };
    const works = [
      WorkType.tuoi,
      WorkType.boPhan,
      WorkType.phunLa,
      WorkType.danhCo,
      WorkType.tiaCanh,
      WorkType.tuoiPhan,
      WorkType.cotTrai,
    ];

    for (var offset = -40; offset <= 5; offset++) {
      final date = Day.add(today, offset);
      final count = _rnd.nextInt(3);
      for (var k = 0; k < count; k++) {
        final work = works[_rnd.nextInt(works.length)];
        final candidates = byWork[work] ?? const [];
        final status = offset > 0
            ? ShiftStatus.planned
            : offset == 0
                ? (k == 0 ? ShiftStatus.inProgress : ShiftStatus.planned)
                : ShiftStatus.done;
        await shifts.create(ShiftInput(
          workTypes: [work],
          date: date,
          status: status,
          plotIds: [plots[_rnd.nextInt(plots.length)]],
          waterMin: work == WorkType.tuoi ? 20 + _rnd.nextInt(5) * 10 : null,
          images: offset <= 0 ? _images(date) : const [],
          materials: [
            if (candidates.isNotEmpty)
              MaterialInput(
                itemId: items[candidates[_rnd.nextInt(candidates.length)]]!,
                qty: (_rnd.nextInt(3) + 1).toDouble() / 2,
              ),
          ],
          labor: [
            LaborInput(
              worker: _workers[_rnd.nextInt(_workers.length)],
              task: _tasks[_rnd.nextInt(_tasks.length)],
              unitPrice: (_rnd.nextInt(4) + 5) * 50000,
            ),
          ],
        ));
      }
    }

    // Một chuỗi ca tưới 4 ngày (hôm qua Đã làm, hôm nay Đang làm, 2 ngày
    // tới Chưa làm).
    await shifts.create(ShiftInput(
      workTypes: const [WorkType.tuoi],
      date: Day.add(today, -1),
      days: 4,
      status: ShiftStatus.inProgress,
      plotIds: [plots.first],
      waterMin: 40,
    ));
  }

  Future<void> _expenses(UndoWriter w, DateTime today) async {
    const cats = [
      ExpenseCategory.dien,
      ExpenseCategory.xang,
      ExpenseCategory.dau,
      ExpenseCategory.suaChua,
      ExpenseCategory.thueDat,
      ExpenseCategory.laiVay,
      ExpenseCategory.khac,
    ];
    for (var i = 0; i < 24; i++) {
      final id = IdGen.next();
      final cat = cats[_rnd.nextInt(cats.length)];
      await w.upsert(
        db.expenses,
        id,
        ExpensesCompanion.insert(
          id: id,
          category: cat,
          name: Value(cat.label),
          date: Day.add(today, -_rnd.nextInt(90)),
          amount: (_rnd.nextInt(40) + 1) * 25000,
        ),
      );
    }
  }

  /// Chốt công đến 14 ngày trước (mỗi người một khoản, có kỳ trả).
  Future<void> _payments(UndoWriter w, DateTime today) async {
    final cutoff = Day.add(today, -14);
    final rows = await (db.select(db.labor).join([
      innerJoin(db.shifts, db.shifts.id.equalsExp(db.labor.shiftId)),
    ])
          ..where(db.shifts.date.isSmallerThanValue(cutoff)))
        .get();
    final byWorker = <String, List<(LaborRow, DateTime)>>{};
    for (final r in rows) {
      final l = r.readTable(db.labor);
      (byWorker[l.worker] ??= []).add((l, r.readTable(db.shifts).date));
    }
    for (final e in byWorker.entries) {
      final pid = IdGen.next();
      final from = e.value.map((x) => x.$2).reduce((a, b) => a.isBefore(b) ? a : b);
      await w.upsert(
        db.payments,
        pid,
        PaymentsCompanion.insert(
          id: pid,
          worker: e.key,
          type: PaymentType.tra,
          date: cutoff,
          amount: e.value.fold(0, (s, x) => s + x.$1.amount),
          periodFrom: Value(from),
          periodTo: Value(cutoff),
          note: const Value('Chốt công'),
        ),
      );
      for (final (l, _) in e.value) {
        await w.patch(db.labor, l.id, LaborCompanion(paidBy: Value(pid)));
      }
    }
  }
}
