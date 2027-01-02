import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/services/mix_order.dart';
import '../../domain/models/details.dart';
import '../../domain/models/farm_enums.dart';
import '../../domain/models/item_image.dart';
import '../../domain/models/money_entry.dart';
import '../../domain/models/photo.dart';
import '../../domain/models/shift.dart';
import '../../domain/models/stock_item.dart';
import '../local/app_database.dart';

/// Truy vấn chỉ-đọc cho giao diện: stream từ Drift → model domain.
/// Mọi stream tự phát lại khi bảng liên quan thay đổi.
/// Bỏ qua hàng đã xóa mềm.
class FarmQueries {
  FarmQueries(this.db);

  final AppDatabase db;

  /// Điều kiện SQL (bảng ca alias `s`): ca có trừ kho / tính tiền phân thuốc.
  /// Ca thứ 2+ của chuỗi chỉ dùng phần còn lại của ca trước (useLeft, không
  /// pha thêm) thì không trừ kho → không tính lại tiền, lượng dùng.
  /// Khớp [ShiftSeries.deductsStock].
  static const _deducts = "(s.ser IS NULL OR NOT json_valid(s.ser) OR NOT ("
      "COALESCE(json_extract(s.ser, '\$.i'), 1) > 1 AND "
      "COALESCE(json_extract(s.ser, '\$.useLeft'), 0) = 1 AND "
      "COALESCE(json_extract(s.ser, '\$.more'), 0) = 0))";

  /// Ca làm kèm tiền công và tiền phân thuốc/vật tư (`shift_items.amount`),
  /// mới nhất trước; trong ngày xếp Đang làm → Chưa làm → Đã làm → Kết thúc sớm.
  Stream<List<Shift>> watchShifts() {
    return db
        .customSelect(
          'SELECT s.*, '
          'COALESCE((SELECT SUM(l.amount) FROM labor l '
          '  WHERE l.shift_id = s.id AND l.deleted = 0), 0) AS labor_cost, '
          'COALESCE((SELECT SUM(m.amount) FROM shift_items m '
          '  WHERE m.shift_id = s.id AND m.deleted = 0 AND $_deducts), 0) '
          '  AS material_cost, '
          '(SELECT w.rain FROM weather_daily w WHERE w.id = substr(s.date, 1, 10) '
          '  AND w.deleted = 0) AS rain_mm, '
          'p.name AS plot_name '
          'FROM shifts s '
          'LEFT JOIN plots p ON p.id = json_extract(s.plot_ids, \'\$[0]\') '
          'WHERE s.deleted = 0 '
          'ORDER BY s.date DESC',
          readsFrom: {db.shifts, db.labor, db.shiftItems, db.plots, db.weatherDaily},
        )
        .watch()
        .map((rows) {
      final list = [
        for (final r in rows) _shift(db.shifts.map(r.data), r),
      ];
      list.sort((a, b) {
        final c = b.date.compareTo(a.date);
        if (c != 0) return c;
        return a.status.sortOrder.compareTo(b.status.sortOrder);
      });
      return list;
    });
  }

  static Shift _shift(ShiftRow s, QueryRow r) => Shift(
        id: s.id,
        name: s.title,
        date: s.date,
        status: s.status,
        series: ShiftSeries.fromJson(s.ser),
        workType: s.workTypes.isEmpty
            ? 'Khác'
            : s.workTypes.map(WorkType.labelOf).join(', '),
        workCodes: [for (final c in s.workTypes) WorkType.normalize(c)],
        waterMin: s.waterMin,
        weather: s.weather,
        rainMm: r.readNullable<double>('rain_mm'),
        plot: r.readNullable<String>('plot_name') ?? '',
        laborCost: r.read<int>('labor_cost'),
        materialCost: r.read<int>('material_cost'),
      );

  /// Mặt hàng kho kèm lượng dự kiến dùng (tổng trong các ca Chưa làm).
  Stream<List<StockItem>> watchStockItems() {
    return db
        .customSelect(
          'SELECT i.*, COALESCE((SELECT SUM(m.qty) FROM shift_items m '
          '  JOIN shifts s ON s.id = m.shift_id '
          "  WHERE m.item_id = i.id AND m.deleted = 0 AND s.deleted = 0 "
          "  AND s.status = 'planned' AND $_deducts), 0) AS planned_qty, "
          // Tổng tiền đã chi mua từ đầu = tổng phiếu nhập (số lượng x đơn giá).
          'COALESCE((SELECT SUM(mv.qty * COALESCE(mv.unit_cost, 0)) '
          '  FROM stock_moves mv WHERE mv.item_id = i.id AND mv.deleted = 0 '
          "  AND mv.type = 'nhap'), 0) AS purchased "
          'FROM items i WHERE i.deleted = 0 ORDER BY i.name',
          readsFrom: {db.items, db.shiftItems, db.shifts, db.stockMoves},
        )
        .watch()
        .map((rows) => [
              for (final r in rows)
                _item(db.items.map(r.data),
                    (r.data['planned_qty'] as num).toDouble(),
                    (r.data['purchased'] as num).round()),
            ]);
  }

  static StockItem _item(ItemRow i, double planned, [int purchased = 0]) =>
      StockItem(
        id: i.id,
        name: i.name,
        kind: i.kind,
        group: i.groupName ?? 'Khác',
        unit: i.unit,
        quantity: i.qtyOnHand,
        avgPrice: i.avgCost.round(),
        lowThreshold: i.minStock,
        plannedQty: planned,
        lastInDate: i.lastInDate,
        purchased: purchased,
      );

  /// Công làm (ngày công = ngày ca), mới nhất trước. Bỏ công của ca
  /// Chưa làm (chưa phát sinh).
  Stream<List<LaborEntry>> watchLabor() {
    final q = db.select(db.labor).join([
      innerJoin(db.shifts, db.shifts.id.equalsExp(db.labor.shiftId)),
    ])
      ..where(db.labor.deleted.equals(false) &
          db.shifts.deleted.equals(false) &
          db.shifts.status.equalsValue(ShiftStatus.planned).not())
      ..orderBy([OrderingTerm.desc(db.shifts.date)]);
    return q.watch().map((rows) => [
          for (final r in rows)
            _labor(r.readTable(db.labor), r.readTable(db.shifts)),
        ]);
  }

  static LaborEntry _labor(LaborRow l, ShiftRow s) {
    final t = (l.task ?? '').trim();
    final task = t.isNotEmpty
        ? WorkType.labelOf(t)
        : (s.workTypes.isNotEmpty ? WorkType.labelOf(s.workTypes.first) : 'Khác');
    return LaborEntry(
      id: l.id,
      worker: l.worker,
      work: t.isNotEmpty ? t : s.title,
      date: s.date,
      amount: l.amount,
      paid: l.paidBy != null && l.paidBy!.isNotEmpty,
      shiftId: s.id,
      task: task,
      units: l.units,
      paidBy: (l.paidBy ?? '').isEmpty ? null : l.paidBy,
    );
  }

  Stream<List<ExpenseEntry>> watchExpenses() {
    final q = db.select(db.expenses)
      ..where((e) => e.deleted.equals(false))
      ..orderBy([(e) => OrderingTerm.desc(e.date)]);
    return q.watch().map((rows) => [
          for (final e in rows)
            ExpenseEntry(
              id: e.id,
              category: e.category.label,
              categoryCode: e.category.code,
              date: e.date,
              amount: e.amount,
              name: e.name ?? '',
              note: e.note ?? '',
            ),
        ]);
  }

  /// Phiếu trả công, mới nhất trước, kèm các ngày công đã thanh toán.
  Stream<List<PaymentEntry>> watchPayments() {
    final pays = (db.select(db.payments)
          ..where((p) => p.deleted.equals(false))
          ..orderBy([
            (p) => OrderingTerm.desc(p.date),
            (p) => OrderingTerm.desc(p.createdAt),
          ]))
        .watch();
    return pays.asyncMap((rows) async {
      final labor = await (db.select(db.labor)
            ..where((l) => l.deleted.equals(false) & l.paidBy.isNotNull()))
          .get();
      final byPay = <String, List<String>>{};
      for (final l in labor) {
        (byPay[l.paidBy!] ??= []).add(l.id);
      }
      return [
        for (final p in rows)
          PaymentEntry(
            id: p.id,
            worker: p.worker,
            date: p.date,
            amount: p.amount,
            debt: p.debt,
            note: p.note ?? '',
            laborIds: byPay[p.id] ?? const [],
          ),
      ];
    });
  }

  /// Các khoản chi từ ca Đã làm / Đang làm (phân thuốc, vật tư, công).
  Stream<List<CostFact>> watchCostFacts() {
    return db
        .customSelect(
          'SELECT s.date AS d, i.kind AS k, m.amount AS a, \'\' AS t, '
          '  0.0 AS u, s.id AS sid, i.name AS n, i.id AS iid, '
          "  COALESCE(NULLIF(TRIM(i.\"group\"), ''), 'Khác') AS g, m.qty AS q, i.unit AS un "
          'FROM shift_items m '
          'JOIN shifts s ON s.id = m.shift_id '
          'JOIN items i ON i.id = m.item_id '
          "WHERE m.deleted = 0 AND s.deleted = 0 AND s.status != 'planned' "
          'AND $_deducts '
          'UNION ALL '
          "SELECT s.date, 'labor', l.amount, "
          "  COALESCE(NULLIF(l.task, ''), json_extract(s.work_types, '\$[0]'), ''), "
          "  l.units, s.id, l.worker, '', '', 0.0, '' FROM labor l "
          'JOIN shifts s ON s.id = l.shift_id '
          "WHERE l.deleted = 0 AND s.deleted = 0 AND s.status != 'planned'",
          readsFrom: {db.shifts, db.shiftItems, db.items, db.labor},
        )
        .watch()
        .map((rows) => [
              for (final r in rows)
                CostFact(
                  date: r.read<DateTime>('d'),
                  bucket: switch (r.read<String>('k')) {
                    'labor' => CostBucket.labor,
                    'phan_thuoc' => CostBucket.drug,
                    _ => CostBucket.supply,
                  },
                  amount: r.read<int>('a'),
                  task: r.read<String>('t').isEmpty
                      ? ''
                      : WorkType.labelOf(r.read<String>('t')),
                  units: (r.data['u'] as num).toDouble(),
                  shiftId: r.read<String>('sid'),
                  itemId: (r.data['iid'] as String?) ?? '',
                  name: (r.data['n'] as String?) ?? '',
                  group: (r.data['g'] as String?) ?? '',
                  qty: ((r.data['q'] as num?) ?? 0).toDouble(),
                  unit: (r.data['un'] as String?) ?? '',
                ),
            ]);
  }

  /// Tiền đã mua phân thuốc / vật tư: mỗi phiếu nhập kho (`nhap`, chưa xóa)
  /// = một khoản, tiền = số lượng × đơn giá nhập; ngày = ngày phiếu.
  /// Gồm cả hàng chưa dùng (đã mua là đã chi).
  Stream<List<CostFact>> watchPurchaseFacts() {
    return db
        .customSelect(
          'SELECT mv.date AS d, i.kind AS k, '
          '  ROUND(mv.qty * COALESCE(mv.unit_cost, 0)) AS a, '
          '  i.id AS iid, i.name AS n, '
          "  COALESCE(NULLIF(TRIM(i.\"group\"), ''), 'Khác') AS g, "
          '  mv.qty AS q, i.unit AS un '
          'FROM stock_moves mv JOIN items i ON i.id = mv.item_id '
          "WHERE mv.deleted = 0 AND mv.type = 'nhap'",
          readsFrom: {db.stockMoves, db.items},
        )
        .watch()
        .map((rows) => [
              for (final r in rows)
                CostFact(
                  date: r.read<DateTime>('d'),
                  bucket: r.read<String>('k') == 'phan_thuoc'
                      ? CostBucket.drug
                      : CostBucket.supply,
                  amount: ((r.data['a'] as num?) ?? 0).round(),
                  itemId: r.read<String>('iid'),
                  name: (r.data['n'] as String?) ?? '',
                  group: (r.data['g'] as String?) ?? '',
                  qty: ((r.data['q'] as num?) ?? 0).toDouble(),
                  unit: (r.data['un'] as String?) ?? '',
                ),
            ]);
  }

  /// Các đợt thu hoạch kèm hạng, mới nhất trước.
  Stream<List<HarvestBatchView>> watchHarvest() {
    return db
        .customSelect(
          'SELECT b.id AS bid, b.season_id AS sid, b.batch_no AS no, '
          '  b.date AS d, b.cycle_id AS cid, b.note AS n, '
          '  g.grade AS gr, g.kg AS kg, g.price_per_kg AS pr '
          'FROM harvest_batches b '
          'LEFT JOIN harvest_grades g ON g.batch_id = b.id AND g.deleted = 0 '
          'WHERE b.deleted = 0',
          readsFrom: {db.harvestBatches, db.harvestGrades},
        )
        .watch()
        .map((rows) {
      final map = <String, HarvestBatchView>{};
      final grades = <String, List<HarvestGradeLine>>{};
      for (final r in rows) {
        final id = r.read<String>('bid');
        map.putIfAbsent(
            id,
            () => HarvestBatchView(
                  id: id,
                  seasonId: r.readNullable<String>('sid'),
                  batchNo: r.read<int>('no'),
                  date: r.read<DateTime>('d'),
                  cycleId: r.readNullable<String>('cid'),
                  note: r.readNullable<String>('n') ?? '',
                ));
        final gr = r.readNullable<String>('gr');
        if (gr != null) {
          (grades[id] ??= []).add(HarvestGradeLine(
            grade: byCode(HarvestGrade.values, gr),
            kg: (r.data['kg'] as num).toDouble(),
            pricePerKg: r.read<int>('pr'),
          ));
        }
      }
      final list = [
        for (final b in map.values)
          HarvestBatchView(
            id: b.id,
            seasonId: b.seasonId,
            batchNo: b.batchNo,
            date: b.date,
            cycleId: b.cycleId,
            note: b.note,
            grades: (grades[b.id] ?? const <HarvestGradeLine>[])
              ..sort((a, c) => a.grade.index.compareTo(c.grade.index)),
          ),
      ]..sort((a, b) {
          final c = b.date.compareTo(a.date);
          return c != 0 ? c : b.batchNo.compareTo(a.batchNo);
        });
      return list;
    });
  }

  /// Vật tư + công của một ca (khung chi tiết ca).
  Stream<ShiftLines> watchShiftLines(String shiftId) {
    final mats = (db.select(db.shiftItems).join([
      innerJoin(db.items, db.items.id.equalsExp(db.shiftItems.itemId)),
      // Cột `mix` của ca giữ thứ tự pha.
      leftOuterJoin(db.shifts, db.shifts.id.equalsExp(db.shiftItems.shiftId)),
    ])
          ..where(db.shiftItems.shiftId.equals(shiftId) &
              db.shiftItems.deleted.equals(false))
          ..orderBy([OrderingTerm.asc(db.shiftItems.createdAt)]))
        .watch();
    final labor = (db.select(db.labor)
          ..where((l) => l.shiftId.equals(shiftId) & l.deleted.equals(false)))
        .watch();
    // Gộp 2 stream: phát lại khi một trong hai đổi.
    late List<ShiftMaterialLine> m;
    late List<ShiftLaborLine> l;
    var hasM = false, hasL = false;
    final controller = StreamController<ShiftLines>();
    StreamSubscription<void>? a, b;
    void emit() {
      if (hasM && hasL) controller.add(ShiftLines(materials: m, labor: l));
    }

    controller
      ..onListen = () {
        a = mats.listen((found) {
          final rows = MixOrder.sort(
              found,
              found.firstOrNull?.readTableOrNull(db.shifts)?.mix,
              (r) => r.readTable(db.shiftItems).id);
          m = [
            for (final r in rows)
              ShiftMaterialLine(
                itemId: r.readTable(db.shiftItems).itemId,
                itemName: r.readTable(db.items).name,
                qty: r.readTable(db.shiftItems).qty,
                unit: r.readTable(db.items).unit,
                amount: r.readTable(db.shiftItems).amount,
                kind: r.readTable(db.items).kind,
              ),
          ];
          hasM = true;
          emit();
        }, onError: controller.addError);
        b = labor.listen((rows) {
          l = [
            for (final r in rows)
              ShiftLaborLine(
                worker: r.worker,
                task: r.task,
                amount: r.amount,
                paid: r.paidBy != null && r.paidBy!.isNotEmpty,
              ),
          ];
          hasL = true;
          emit();
        }, onError: controller.addError);
      }
      ..onCancel = () async {
        await a?.cancel();
        await b?.cancel();
      };
    return controller.stream;
  }

  /// Lịch sử nhập / xuất / kiểm kê của một mặt hàng, mới nhất trước.
  Stream<List<StockMoveView>> watchItemMoves(String itemId) {
    final q = db.select(db.stockMoves)
      ..where((m) => m.itemId.equals(itemId) & m.deleted.equals(false))
      ..orderBy([
        (m) => OrderingTerm.desc(m.date),
        (m) => OrderingTerm.desc(m.createdAt),
      ]);
    return q.watch().map((rows) => [
          for (final m in rows)
            StockMoveView(
              id: m.id,
              date: m.date,
              type: m.type,
              qty: m.qty,
              unitCost: m.unitCost,
              fromShift: StockSource.isShift(m.source),
              note: m.note,
            ),
        ]);
  }

  /// Thư viện ảnh: gom `images` của ca và mặt hàng kho (như bản PWA).
  Stream<List<Photo>> watchPhotos() {
    return db
        .customSelect(
          'SELECT j.value AS img, s.date AS d, s.title AS lbl, '
          "  s.id AS sid, NULL AS iid, 'shift' AS k "
          'FROM shifts s, json_each(s.images) j WHERE s.deleted = 0 '
          'UNION ALL '
          // Chỉ dùng khi mặt hàng không có phiếu nhập và ảnh không ghi ngày.
          'SELECT j.value, i.updated_at, i.name, '
          '  NULL, i.id, i.kind '
          'FROM items i, json_each(i.images) j WHERE i.deleted = 0',
          readsFrom: {db.shifts, db.items, db.stockMoves},
        )
        .watch()
        .asyncMap((rows) async {
      final receipts = <String, List<DateTime>>{};
      final moves = await (db.select(db.stockMoves)
            ..where((m) =>
                m.deleted.equals(false) & m.type.equalsValue(StockMoveType.nhap)))
          .get();
      for (final m in moves) {
        (receipts[m.itemId] ??= []).add(m.date);
      }
      final list = <Photo>[];
      for (final r in rows) {
        final raw = r.readNullable<String>('img');
        final img = raw == null ? null : jsonDecode(raw);
        if (img is! Map) continue;
        final id = '${img['id'] ?? ''}';
        final itemId = r.readNullable<String>('iid');
        final d = r.read<DateTime>('d');
        final day = itemId == null
            ? DateTime(d.year, d.month, d.day)
            : PhotoDates.ofItem(
                PhotoDates.added(img), receipts[itemId] ?? const [], d);
        list.add(Photo(
          id: id,
          date: day,
          ts: PhotoDates.ts(img['ts']),
          label: (img['label'] as String?) ?? r.read<String>('lbl'),
          colorValue: _placeholderColor(id),
          localPath: img['local'] as String?,
          shiftId: r.readNullable<String>('sid'),
          itemId: itemId,
          source: switch (r.read<String>('k')) {
            'phan_thuoc' => PhotoSource.pesticide,
            'vat_tu' => PhotoSource.supply,
            _ => PhotoSource.shift,
          },
          tag: img['tag'] == null ? '' : ImageTag.fromCode(img['tag']).label,
          fileName: '${img['name'] ?? ''}',
        ));
      }
      list.sort((a, b) => b.date.compareTo(a.date));
      return list;
    });
  }

  /// Màu ô tạm (xanh lá → vàng) ổn định theo id.
  static int _placeholderColor(String id) {
    final hue = (id.hashCode & 0x7FFFFFFF) % 120 + 40.0;
    final h = hue / 60;
    const s = 0.45, v = 0.75;
    const c = v * s;
    final x = c * (1 - ((h % 2) - 1).abs());
    const m = v - c;
    final (r, g, b) = h < 1 ? (c, x, 0.0) : (h < 2 ? (x, c, 0.0) : (0.0, c, x));
    int ch(double val) => ((val + m) * 255).round().clamp(0, 255);
    return 0xFF000000 | (ch(r) << 16) | (ch(g) << 8) | ch(b);
  }
}
