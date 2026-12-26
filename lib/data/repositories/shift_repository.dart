import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show listEquals;

import '../../domain/models/farm_enums.dart';
import '../../domain/models/shift.dart';
import '../../domain/models/stock_item.dart';
import '../../domain/services/day.dart';
import '../../domain/services/shift_form_rules.dart';
import '../../domain/services/mix_order.dart';
import '../../domain/services/shift_naming.dart';
import '../../domain/services/shift_rules.dart';
import '../local/app_database.dart';
import '../local/id_gen.dart';
import 'stock_repository.dart';
import 'db_writes.dart';

/// Một dòng phân thuốc / vật tư trong ca (`shift_items`).
class MaterialInput {
  const MaterialInput({required this.itemId, required this.qty});

  final String itemId;
  final double qty;
}

/// Một dòng công (`labor`).
class LaborInput {
  const LaborInput({
    required this.worker,
    required this.unitPrice,
    this.task,
    this.kind = PayType.ngay,
    this.units = 1,
    this.note,
  });

  final String worker;
  final String? task;
  final PayType kind;
  final double units;
  final int unitPrice;
  final String? note;

  int get amount => (units * unitPrice).round();
}

class ShiftInput {
  const ShiftInput({
    required this.workTypes,
    required this.date,
    this.days = 1,
    this.status = ShiftStatus.planned,
    this.title,
    this.plotIds = const [],
    this.stage,
    this.batchNo,
    this.startTime,
    this.endTime,
    this.cycleId,
    this.waterMin,
    this.recipeId,
    this.remind = const {},
    this.tplName,
    this.weather,
    this.note,
    this.images = const [],
    this.materials = const [],
    this.labor = const [],
    this.extraWorkCodes = const [],
  });

  final List<WorkType> workTypes;

  /// Mã loại việc tự thêm (không thuộc 14 loại có sẵn).
  final List<String> extraWorkCodes;

  /// Mọi mã loại việc sẽ lưu vào shifts.workTypes.
  List<String> get workCodes => [
        for (final t in workTypes) t.code,
        ...extraWorkCodes,
      ];
  final DateTime date;

  /// "Ca dài ngày": số ngày n → tạo sẵn chuỗi n ca từng ngày (chỉ khi tạo mới).
  final int days;
  final ShiftStatus status;

  /// null → tự đặt tên.
  final String? title;
  final List<String> plotIds;
  final GrowthStage? stage;
  final int? batchNo;
  final String? startTime;
  final String? endTime;
  final String? cycleId;
  final int? waterMin;
  final String? recipeId;
  final Map<String, Object?> remind;
  final String? tplName;
  final String? weather;
  final String? note;

  /// Ảnh: [{id, shotDate, ts, fileId, thumbId…}] như bản PWA.
  final List<Object?> images;
  final List<MaterialInput> materials;
  final List<LaborInput> labor;

  /// Bản chép sang ngày [date] (Nhân bản): ca dự kiến, không chép ảnh / mẫu.
  ShiftInput asCopy(DateTime date,
          {int days = 1, List<MaterialInput>? materials}) =>
      ShiftInput(
        workTypes: workTypes,
        extraWorkCodes: extraWorkCodes,
        date: date,
        days: days,
        title: title,
        plotIds: plotIds,
        stage: stage,
        batchNo: batchNo,
        cycleId: cycleId,
        waterMin: waterMin,
        recipeId: recipeId,
        remind: remind,
        note: note,
        materials: materials ?? this.materials,
        labor: labor,
      );
}

/// Người làm + giá / kiểu công gần nhất (gợi ý khi thêm công).
class WorkerRate {
  const WorkerRate({
    required this.worker,
    required this.kind,
    required this.unitPrice,
    this.task,
  });

  final String worker;
  final PayType kind;
  final int unitPrice;
  final String? task;
}

/// Ca làm: lưu ca / chuỗi ca, áp quy tắc trạng thái, đồng bộ trừ/hoàn kho và
/// nhắc `ke_hoach` (đánh dấu ca dự kiến như bản PWA).
class ShiftRepository {
  ShiftRepository(
    this.db,
    this.writes,
    this.stock, {
    DateTime Function()? clock,
    String Function()? newId,
  })  : _clock = clock ?? DateTime.now,
        _newId = newId ?? IdGen.next;

  final AppDatabase db;
  final DbWrites writes;
  final StockRepository stock;
  final DateTime Function() _clock;
  final String Function() _newId;

  static const lastRolloverKey = 'sys.lastRolloverDay';

  /// Id nhắc "ca dự kiến" của ca (bản PWA: `rm_<shiftId>_plan`).
  static String planId(String shiftId) => 'rm_${shiftId}_plan';

  DateTime get _today => Day.of(_clock());

  // ================================================================ Đọc

  Future<ShiftRow> shift(String id) =>
      (db.select(db.shifts)..where((s) => s.id.equals(id))).getSingle();

  /// Ca còn hiệu lực (chưa xóa mềm) — dùng cho mọi thao tác của người dùng.
  Future<ShiftRow> _live(String id) async {
    final row = await shift(id);
    if (row.deleted) throw const ShiftRuleException('Ca này đã bị xóa.');
    return row;
  }

  /// Phân thuốc / vật tư của ca theo thứ tự pha.
  Future<List<ShiftItemRow>> materials(String shiftId) async {
    final rows = await (db.select(db.shiftItems)
          ..where((m) => m.shiftId.equals(shiftId) & m.deleted.equals(false))
          ..orderBy([(m) => OrderingTerm.asc(m.createdAt)]))
        .get();
    final s = await (db.select(db.shifts)..where((x) => x.id.equals(shiftId)))
        .getSingleOrNull();
    return MixOrder.sort(rows, s?.mix, (m) => m.id);
  }

  Future<List<LaborRow>> labor(String shiftId) => (db.select(db.labor)
        ..where((l) => l.shiftId.equals(shiftId) & l.deleted.equals(false)))
      .get();

  /// Các ca trong chuỗi [seriesId], theo thứ tự i.
  Future<List<ShiftRow>> members(String seriesId) async {
    final rows = await (db.select(db.shifts)
          ..where((s) =>
              s.deleted.equals(false) &
              const CustomExpression<String>("json_extract(ser, '\$.id')")
                  .equals(seriesId)))
        .get();
    rows.sort((a, b) =>
        (seriesOf(a)?.i ?? 0).compareTo(seriesOf(b)?.i ?? 0));
    return rows;
  }

  Stream<List<ShiftRow>> watchRange(DateTime from, DateTime to) =>
      (db.select(db.shifts)
            ..where((s) =>
                s.deleted.equals(false) &
                s.date.isBetweenValues(Day.of(from), Day.of(to)))
            ..orderBy([(s) => OrderingTerm.asc(s.date)]))
          .watch();

  /// Ca Chưa làm / Đang làm (khối "Ca làm dự kiến").
  Stream<List<ShiftRow>> watchOpen() => (db.select(db.shifts)
        ..where((s) =>
            s.deleted.equals(false) &
            s.status.isInValues([ShiftStatus.planned, ShiftStatus.inProgress]))
        ..orderBy([(s) => OrderingTerm.asc(s.date)]))
      .watch();

  static ShiftSeries? seriesOf(ShiftRow r) => ShiftSeries.fromJson(r.ser);

  static ShiftState stateOf(ShiftRow r) => ShiftState(
      id: r.id, date: r.date, status: r.status, series: seriesOf(r));

  /// Ngày gợi ý cho form Thêm ca.
  DateTime defaultNewShiftDate({DateTime? diarySelectedDay}) =>
      ShiftRules.defaultNewShiftDate(
          now: _clock(), diarySelectedDay: diarySelectedDay);

  /// Cờ `doing` / `som` của bản PWA tương ứng với trạng thái.
  static ShiftsCompanion statusFields(ShiftStatus s) => ShiftsCompanion(
        status: Value(s),
        doing: Value(s == ShiftStatus.inProgress),
        som: Value(s == ShiftStatus.endedEarly),
      );

  // ================================================================ Lưu ca

  /// Thêm ca. `days > 1` → tạo chuỗi ca từng ngày: mỗi ca chép thông tin,
  /// phân thuốc / vật tư và công; ser = {id: ca đầu, i, n, useLeft, more}.
  /// Trả về id ca đầu tiên.
  Future<String> create(ShiftInput input) async {
    final title = input.title ?? await _autoName(input);
    final plan = ShiftRules.seriesPlan(
        start: input.date, n: input.days, status: input.status, today: _today);
    return writes.run((w) async {
      final first = _newId();
      for (var i = 0; i < plan.length; i++) {
        final (date, status) = plan[i];
        final id = i == 0 ? first : _newId();
        final ser = input.days > 1
            ? ShiftSeries(id: first, i: i + 1, n: input.days)
            : null;
        await _writeShift(w, id, input, title,
            date: date, status: status, ser: ser, isNew: true);
        await _afterChange(w, id);
      }
      return first;
    });
  }

  /// Nhân bản ca (Như ca trước / Nhân bản ca): chép thông tin, phân thuốc,
  /// vật tư và công làm sang ngày [date] thành ca dự kiến (chưa trừ kho).
  Future<String> duplicate(String sourceId, DateTime date) async =>
      create((await inputOf(sourceId)).asCopy(date));

  /// Toàn bộ nội dung một ca dưới dạng [ShiftInput] (nạp form Sửa / Nhân bản).
  Future<ShiftInput> inputOf(String id) async {
    final src = await _live(id);
    final mats = await materials(id);
    final labs = await labor(id);
    return ShiftInput(
      workTypes: _workTypes(src),
      extraWorkCodes: [
        for (final c in src.workTypes)
          if (WorkType.tryCode(c) == null) c,
      ],
      date: src.date,
      status: src.status,
      title: src.title,
      plotIds: src.plotIds,
      stage: src.stage,
      batchNo: src.batchNo,
      startTime: src.startTime,
      endTime: src.endTime,
      cycleId: src.cycleId,
      waterMin: src.waterMin,
      recipeId: src.recipeId,
      remind: src.remind,
      tplName: src.tplName,
      weather: src.weather,
      note: src.note,
      images: src.images,
      materials: [
        for (final m in mats) MaterialInput(itemId: m.itemId, qty: m.qty),
      ],
      labor: [
        for (final l in labs)
          LaborInput(
            worker: l.worker,
            task: l.task,
            kind: l.kind,
            units: l.units,
            unitPrice: l.unitPrice,
          ),
      ],
    );
  }

  /// Một ca (kể cả đã xóa mềm) dưới dạng stream — chi tiết / form.
  Stream<ShiftRow?> watchRow(String id) =>
      (db.select(db.shifts)..where((s) => s.id.equals(id))).watchSingleOrNull();

  /// Đặt / bỏ tên ca mẫu ([name] rỗng hoặc null = bỏ mẫu).
  Future<void> saveTemplate(String id, String? name) async {
    await _live(id);
    final n = name?.trim();
    final value = (n == null || n.isEmpty) ? null : n;
    await writes.run((w) => w.patch(db.shifts, id, ShiftsCompanion(
        tplName: Value(value),
        updatedAt: Value(DateTime.now()),
      )),
    );
  }

  /// Các ca mẫu (mới lưu trước), mỗi tên mẫu một ca.
  Stream<List<ShiftRow>> watchTemplates() => (db.select(db.shifts)
        ..where((s) => s.deleted.equals(false) & s.tplName.isNotNull())
        ..orderBy([(s) => OrderingTerm.desc(s.updatedAt)]))
      .watch()
      .map((rows) {
        final seen = <String>{};
        return [
          for (final r in rows)
            if (r.tplName!.trim().isNotEmpty && seen.add(r.tplName!.trim())) r,
        ];
      });

  /// Người làm đã dùng: giá + kiểu công gần nhất của mỗi người (mới nhất trước).
  Future<List<WorkerRate>> workerRates() async {
    // Gần nhất theo ngày ca (cùng ngày thì theo thứ tự nhập).
    final q = db.select(db.labor).join([
      innerJoin(db.shifts, db.shifts.id.equalsExp(db.labor.shiftId)),
    ])
      ..where(db.labor.deleted.equals(false) & db.shifts.deleted.equals(false))
      ..orderBy([
        OrderingTerm.desc(db.shifts.date),
        OrderingTerm.desc(db.labor.createdAt),
      ])
      ..limit(800);
    final rows = [for (final r in await q.get()) r.readTable(db.labor)];
    final seen = <String>{};
    return [
      for (final l in rows)
        if (l.worker.trim().isNotEmpty && seen.add(l.worker.trim()))
          WorkerRate(
            worker: l.worker.trim(),
            kind: l.kind,
            unitPrice: l.unitPrice,
            task: l.task,
          ),
    ];
  }

  /// Giai đoạn đề xuất cho ca ngày [date]: theo vụ / chu kỳ gần nhất
  /// (ưu tiên chu kỳ của lô [plotId]).
  Future<GrowthStage?> suggestStage(DateTime date, {String? plotId}) async {
    final cycles = await (db.select(db.cycles)
          ..where((c) => c.deleted.equals(false))
          ..orderBy([(c) => OrderingTerm.desc(c.bloomStartDate)]))
        .get();
    final cycle = cycles.where((c) => plotId != null && c.plotId == plotId)
            .firstOrNull ??
        cycles.firstOrNull;
    DateTime? seasonStart;
    final sid = cycle?.seasonId;
    if (sid != null) {
      seasonStart = (await (db.select(db.seasons)
                ..where((s) => s.id.equals(sid)))
              .getSingleOrNull())
          ?.startDate;
    }
    seasonStart ??= (await (db.select(db.seasons)
              ..where((s) => s.deleted.equals(false))
              ..orderBy([(s) => OrderingTerm.desc(s.startDate)])
              ..limit(1))
            .getSingleOrNull())
        ?.startDate;
    return StageSuggest.suggest(
      date: date,
      seasonStart: seasonStart ?? cycle?.bloomStartDate,
      pollinationDate: cycle?.pollinationDate,
    );
  }

  /// Sửa ca (giữ nguyên trạng thái & vị trí trong chuỗi; ca tương lai luôn
  /// Chưa làm). [applyToLater]: áp lô, loại việc, giai đoạn, công, ghi chú…
  /// cho các ca Chưa làm phía sau trong chuỗi — số lượng phân thuốc chỉ đổi
  /// ở ca này.
  Future<void> update(
    String id,
    ShiftInput input, {
    bool applyToLater = false,
  }) async {
    final row = await _live(id);
    final title = input.title ?? await _autoName(input);
    await writes.run((w) async {
      final status =
          ShiftRules.normalizeStatus(input.date, row.status, _today);
      await _writeShift(w, id, input, title,
          date: input.date, status: status, ser: seriesOf(row), isNew: false);
      await _afterChange(w, id);

      final ser = seriesOf(row);
      if (!applyToLater || ser == null) return;
      for (final m in await laterPending(id)) {
        await w.patch(
          db.shifts,
          m.id,
          ShiftsCompanion(
            title: Value(title),
            workTypes: Value(input.workCodes),
            stage: Value(input.stage),
            batchNo: Value(input.batchNo),
            plotIds: Value(input.plotIds),
            recipeId: Value(input.recipeId),
            note: Value(input.note),
            waterMin: Value(input.waterMin),
            cycleId: Value(input.cycleId),
            updatedAt: Value(DateTime.now()),
          ),
        );
        await _replaceLabor(w, m.id, input.labor);
        await _afterChange(w, m.id);
      }
    });
  }

  /// Các ca Chưa làm phía sau ca [id] trong cùng chuỗi.
  Future<List<ShiftRow>> laterPending(String id) async {
    final row = await shift(id);
    final ser = seriesOf(row);
    if (ser == null) return const [];
    return [
      for (final m in await members(ser.id))
        if ((seriesOf(m)?.i ?? 0) > ser.i && m.status == ShiftStatus.planned) m,
    ];
  }

  /// Ca thứ 2+: "Dùng phân thuốc còn lại của ca trước" / "Pha thêm".
  /// Không pha thêm mà chỉ dùng phần còn lại → không trừ kho.
  Future<void> setSeriesOptions(String id, {bool? useLeft, bool? more}) async {
    final row = await _live(id);
    final ser = seriesOf(row);
    if (ser == null || ser.i < 2) {
      throw const ShiftRuleException('Chỉ áp dụng cho ca thứ 2 trở đi.');
    }
    final next = ser.copyWith(useLeft: useLeft, more: more);
    await writes.run((w) async {
      await w.patch(db.shifts, id, ShiftsCompanion(
        ser: Value(next.toJson()),
        updatedAt: Value(DateTime.now()),
      ));
      await _afterChange(w, id);
    });
  }

  /// Các dòng thuộc loại [kind] (null = mọi loại).
  Future<List<MaterialInput>> _ofKind(
          List<MaterialInput> rows, StockKind? kind) async =>
      [
        for (final m in rows)
          if (kind == null || (await stock.item(m.itemId)).kind == kind) m,
      ];

  /// Ca [id] còn dư [kind] mà ca kế tiếp trong chuỗi đã là ca Chưa làm dùng phần
  /// còn lại (loại kia) → thêm loại này vào chính ca đó, không trừ kho.
  /// Trả về ngày của ca được thêm.
  Future<DateTime> addLeftover(String id, StockKind kind) async {
    final ser = seriesOf(await _live(id));
    final next = ser == null
        ? null
        : (await members(ser.id))
            .where((m) => (seriesOf(m)?.i ?? 1) > ser.i)
            .firstOrNull;
    if (next == null ||
        next.status != ShiftStatus.planned ||
        seriesOf(next)!.deductsStock) {
      throw const ShiftRuleException('Chỉ làm tiếp từ ca cuối của chuỗi.');
    }
    final now = (await inputOf(next.id)).materials;
    final have = {for (final m in now) m.itemId};
    final add = await _ofKind((await inputOf(id)).materials, kind);
    await writes.run((w) async {
      await _writeLines(
          w,
          next.id,
          [
            ...now,
            for (final m in add)
              if (!have.contains(m.itemId)) m,
          ],
          keepOld: true);
      await w.patch(db.shifts, next.id,
          ShiftsCompanion(updatedAt: Value(DateTime.now())));
      await _afterChange(w, next.id);
    });
    return next.date;
  }

  /// Còn thuốc dư → làm tiếp vào ngày [date] (mặc định hôm sau ngày ca).
  /// Ca 1 ngày thành chuỗi 2 ngày; ca cuối của chuỗi thì nối thêm 1 ca.
  /// Ca mới chép lô, việc, công, phân thuốc; bật "Dùng phân thuốc còn lại"
  /// và tắt "Pha thêm" → không trừ kho, không tính trùng chi phí.
  /// [kind]: chỉ mang phần dư của loại này (phân thuốc hoặc vật tư) sang.
  /// Trả về id ca mới.
  Future<String> continueLeftover(String id,
      {DateTime? date, StockKind? kind}) async {
    final row = await _live(id);
    final ser = seriesOf(row);
    final mem = ser == null ? [row] : await members(ser.id);
    final i = ser?.i ?? 1;
    if (mem.any((m) => (seriesOf(m)?.i ?? 1) > i)) {
      throw const ShiftRuleException('Chỉ làm tiếp từ ca cuối của chuỗi.');
    }
    final day = Day.of(date ?? Day.add(row.date, 1));
    if (!Day.before(Day.of(row.date), day)) {
      throw const ShiftRuleException('Ngày làm tiếp phải sau ngày của ca.');
    }
    final sid = ser?.id ?? row.id;
    final n = i + 1;
    final src = await inputOf(id);
    final input =
        src.asCopy(day, materials: await _ofKind(src.materials, kind));
    return writes.run((w) async {
      for (final m in mem) {
        final s = seriesOf(m) ?? ShiftSeries(id: sid, i: 1, n: 1);
        await w.patch(db.shifts, m.id, ShiftsCompanion(
          ser: Value(s.copyWith(n: n).toJson()),
          updatedAt: Value(DateTime.now()),
        ));
      }
      final nid = _newId();
      await _writeShift(w, nid, input, row.title,
          date: day,
          status: ShiftStatus.planned,
          ser: ShiftSeries(id: sid, i: n, n: n, useLeft: true, more: false),
          isNew: true);
      await _afterChange(w, nid);
      return nid;
    });
  }

  /// Xóa một ca (không đụng các ca khác trong chuỗi).
  Future<void> delete(String id) async {
    await _live(id);
    await writes.run((w) => _remove(w, id));
  }

  Future<void> _remove(DbWriter w, String id) async {
    final moves = await _shiftMoves(id);
    final items = {for (final m in moves) m.itemId};
    for (final m in moves) {
      await stock.voidMove(w, m.id); // hoàn kho (xóa mềm phiếu)
    }
    for (final m in await materials(id)) {
      await w.delete(db.shiftItems, m.id);
    }
    for (final l in await labor(id)) {
      await w.delete(db.labor, l.id);
    }
    final rems = await (db.select(db.reminders)
          ..where((r) => r.fromShiftId.equals(id) & r.deleted.equals(false)))
        .get();
    for (final r in rems) {
      await w.delete(db.reminders, r.id);
    }
    await w.delete(db.shifts, id);
    for (final itemId in items) {
      await stock.refreshItem(w, itemId);
    }
  }

  Future<void> _writeShift(
    DbWriter w,
    String id,
    ShiftInput input,
    String title, {
    required DateTime date,
    required ShiftStatus status,
    required ShiftSeries? ser,
    required bool isNew,
  }) async {
    final st = ShiftRules.normalizeStatus(date, status, _today);
    await w.upsert(
      db.shifts,
      id,
      statusFields(st).copyWith(
        id: Value(id),
        title: Value(title),
        date: Value(Day.of(date)),
        endDate: const Value(null),
        ser: Value(ser?.toJson()),
        startTime: Value(input.startTime),
        endTime: Value(input.endTime),
        stage: Value(input.stage),
        batchNo: Value(input.batchNo),
        workTypes: Value(input.workCodes),
        plotIds: Value(input.plotIds),
        cycleId: Value(input.cycleId),
        waterMin: Value(input.waterMin),
        recipeId: Value(input.recipeId),
        remind: Value(input.remind),
        tplName: Value(isNew && (ser?.i ?? 1) > 1 ? null : input.tplName),
        weather: Value(input.weather),
        note: Value(input.note),
        // Ca thứ 2+ khi tạo chuỗi không chép ảnh / mẫu (như serClone).
        images: Value(isNew && (ser?.i ?? 1) > 1 ? const [] : input.images),
        updatedAt: Value(DateTime.now()),
      ),
    );

    await _writeLines(w, id, input.materials, keepOld: !isNew);
    await _replaceLabor(w, id, input.labor);
  }

  /// Ghi phân thuốc / vật tư của ca. Khi sửa: dòng cùng mặt hàng GIỮ NGUYÊN
  /// id và giá chụp (như bản PWA) → phiếu `sm_<id>` không đổi mã; dòng bị bỏ
  /// được xóa mềm (phiếu xuất của nó bị hủy ở bước đồng bộ kho).
  Future<void> _writeLines(
    DbWriter w,
    String shiftId,
    List<MaterialInput> rows, {
    required bool keepOld,
  }) async {
    final old = keepOld ? await materials(shiftId) : const <ShiftItemRow>[];
    final unused = [...old];
    final ids = <String>[];
    var order = 0;
    for (final m in rows) {
      final reuse = unused.where((o) => o.itemId == m.itemId).firstOrNull;
      // createdAt tăng dần giữ thứ tự dòng.
      final at = DateTime.now().add(Duration(microseconds: order++));
      if (reuse != null) {
        unused.remove(reuse);
        ids.add(reuse.id);
        final snap = reuse.unitCostSnap ?? (await stock.item(m.itemId)).avgCost;
        await w.patch(db.shiftItems, reuse.id, ShiftItemsCompanion(
          qty: Value(m.qty),
          unitCostSnap: Value(snap),
          amount: Value((m.qty * snap).round()),
          createdAt: Value(at),
          updatedAt: Value(DateTime.now()),
        ));
        continue;
      }
      final mid = _newId();
      ids.add(mid);
      final snap = (await stock.item(m.itemId)).avgCost;
      await w.upsert(
        db.shiftItems,
        mid,
        ShiftItemsCompanion.insert(
          id: mid,
          shiftId: shiftId,
          itemId: m.itemId,
          qty: m.qty,
          unitCostSnap: Value(snap),
          amount: Value((m.qty * snap).round()),
          createdAt: Value(at),
        ),
      );
    }
    for (final o in unused) {
      await w.patch(db.shiftItems, o.id, ShiftItemsCompanion(
        deleted: const Value(true),
        updatedAt: Value(DateTime.now()),
      ));
    }
    final mix = (await shift(shiftId)).mix;
    if (!listEquals(MixOrder.read(mix), ids.length > 1 ? ids : const [])) {
      await w.patch(db.shifts, shiftId, ShiftsCompanion(
        mix: Value(MixOrder.write(mix, ids)),
        updatedAt: Value(DateTime.now()),
      ));
    }
  }

  /// Thay công của ca (giữ các dòng đã trả công).
  Future<void> _replaceLabor(
      DbWriter w, String shiftId, List<LaborInput> rows) async {
    for (final l in await labor(shiftId)) {
      if (l.paidBy == null || l.paidBy!.isEmpty) {
        await w.delete(db.labor, l.id);
      }
    }
    for (final l in rows) {
      final lid = _newId();
      await w.upsert(
        db.labor,
        lid,
        LaborCompanion.insert(
          id: lid,
          shiftId: shiftId,
          worker: l.worker,
          task: Value(l.task),
          kind: l.kind,
          units: Value(l.units),
          unitPrice: l.unitPrice,
          amount: l.amount,
          note: Value(l.note),
        ),
      );
    }
  }

  static List<WorkType> _workTypes(ShiftRow r) => [
        for (final c in r.workTypes)
          if (WorkType.tryCode(c) case final w?) w,
      ];

  Future<String> _autoName(ShiftInput input) async {
    final names = <String>[];
    for (final m in input.materials) {
      names.add((await stock.item(m.itemId)).name);
    }
    return ShiftNaming.autoName(
      workTypes: input.workTypes,
      extraLabels: [for (final c in input.extraWorkCodes) WorkType.labelOf(c)],
      waterMin: input.waterMin,
      materialNames: names,
    );
  }

  // ================================================================ Trạng thái

  /// Chưa làm / Đang làm / Đã làm / Kết thúc sớm.
  Future<void> setStatus(String id, ShiftStatus status) async {
    final row = await _live(id);
    final ser = seriesOf(row);
    final mem = ser == null ? const <ShiftRow>[] : await members(ser.id);
    final ops = ShiftRules.setStatus(stateOf(row), status, _today,
        members: mem.map(stateOf));
    await _run(ops);
  }

  /// Ca dự kiến quá hạn → hoàn thành vào ngày đã chọn.
  Future<void> completeOn(String id, DateTime day) async {
    final row = await _live(id);
    await _run([ShiftRules.completeOn(stateOf(row), day, _today)]);
  }

  /// "Chưa làm hôm nay": dời ca này (và các ca Chưa làm phía sau trong
  /// chuỗi) thêm 1 ngày.
  Future<void> slip(String id) async {
    final row = await _live(id);
    final ser = seriesOf(row);
    final mem = ser == null ? const <ShiftRow>[] : await members(ser.id);
    await _run(ShiftRules.slip(stateOf(row), _today, members: mem.map(stateOf)));
  }

  /// Ca quá hạn → dời sang hôm nay (kéo theo các ca Chưa làm phía sau trong
  /// chuỗi). Chỉ chạy khi người dùng bấm, không tự động.
  Future<void> moveToToday(String id) async {
    final row = await _live(id);
    final ser = seriesOf(row);
    final mem = ser == null ? const <ShiftRow>[] : await members(ser.id);
    await _run(ShiftRules.moveTo(stateOf(row), _today, members: mem.map(stateOf)));
  }

  Future<void> _run(List<ShiftOp> ops) =>
      writes.run((w) => _apply(w, ops));

  /// Áp thao tác: ghi ngày/trạng thái (hoặc bỏ ca), rồi MỚI đồng bộ kho cho
  /// mọi ca bị ảnh hưởng (tránh báo thiếu kho giả ở bước trung gian).
  Future<void> _apply(DbWriter w, List<ShiftOp> ops) async {
    final touched = <String>{};
    for (final op in ops) {
      switch (op) {
        case UpdateShiftOp(:final next):
          await w.patch(
            db.shifts,
            next.id,
            statusFields(next.status).copyWith(
              date: Value(next.date),
              updatedAt: Value(DateTime.now()),
            ),
          );
          touched.add(next.id);
        case RemoveShiftOp(:final id):
          await _remove(w, id);
          touched.remove(id);
      }
    }
    for (final id in touched) {
      await _afterChange(w, id);
    }
  }

  /// Sau mỗi thay đổi ca: đồng bộ phiếu kho và nhắc "ca dự kiến".
  Future<void> _afterChange(DbWriter w, String id) async {
    await _syncStock(w, id);
    await _syncPlan(w, await shift(id));
  }

  // ================================================================ Nhắc ke_hoach

  /// Ca Chưa làm / Đang làm ↔ nhắc `ke_hoach` đang chờ; Đã làm → nhắc xong.
  Future<void> _syncPlan(DbWriter w, ShiftRow row) async {
    final rid = planId(row.id);
    final old = await (db.select(db.reminders)..where((r) => r.id.equals(rid)))
        .getSingleOrNull();
    final content = 'Làm: ${row.title}';
    if (row.status.isPending) {
      final same = old != null &&
          !old.deleted &&
          old.status == ReminderStatus.cho &&
          old.dueDate != null &&
          Day.same(old.dueDate!, row.date) &&
          old.content == content;
      if (same) return;
      await w.upsert(
        db.reminders,
        rid,
        RemindersCompanion(
          id: Value(rid),
          type: const Value(ReminderType.keHoach),
          dueDate: Value(row.date),
          fromShiftId: Value(row.id),
          status: const Value(ReminderStatus.cho),
          content: Value(content),
          edited: const Value(false),
          deleted: const Value(false),
          updatedAt: Value(DateTime.now()),
        ),
      );
    } else if (old != null && old.status == ReminderStatus.cho) {
      await w.patch(db.reminders, rid, RemindersCompanion(
        status: const Value(ReminderStatus.xong),
        updatedAt: Value(DateTime.now()),
      ));
    }
  }

  // ================================================================ Kho theo ca

  Future<List<StockMoveRow>> _shiftMoves(String shiftId) =>
      (db.select(db.stockMoves)
            ..where((m) =>
                m.source.equals(shiftId) &
                m.type.equalsValue(StockMoveType.xuat) &
                m.deleted.equals(false)))
          .get();

  /// Đưa phiếu xuất của ca về đúng trạng thái (stockApply bản PWA):
  /// - Trừ kho ([ShiftRules.deductsStock]): mỗi dòng `shift_items` ↔ một
  ///   phiếu `sm_<dòng>` (xuat, source = id ca, giá = unitCostSnap, ngày ca).
  /// - Không trừ (Chưa làm / chỉ dùng phần còn lại): xóa MỀM phiếu = hoàn kho.
  /// Phiếu theo ca khác (dòng đã bỏ, dữ liệu cũ) cũng bị xóa mềm.
  /// Không cho xuất vượt tồn → [InsufficientStockException], hủy cả giao dịch.
  Future<void> _syncStock(DbWriter w, String shiftId) async {
    final row = await shift(shiftId);
    final state = stateOf(row);
    final lines = await materials(shiftId);
    final deduct = !row.deleted && ShiftRules.deductsStock(state);
    final existing = await _shiftMoves(shiftId);
    final touchedItems = <String>{};

    if (deduct) {
      // Kiểm tra tồn theo tổng từng mặt hàng (bỏ qua phiếu của chính ca này).
      final need = <String, double>{};
      for (final l in lines) {
        need[l.itemId] = (need[l.itemId] ?? 0) + l.qty;
      }
      for (final e in need.entries) {
        final current = existing
            .where((m) => m.itemId == e.key)
            .fold<double>(0, (s, m) => s + m.qty);
        if (e.value <= current + 1e-9) continue;
        final available =
            (await stock.ledger(e.key, excludeShiftId: shiftId)).quantity;
        if (e.value > available + 1e-9) {
          final it = await stock.item(e.key);
          throw InsufficientStockException(
            itemId: e.key,
            itemName: it.name,
            available: available,
            requested: e.value,
          );
        }
      }
    }

    final keep = <String>{};
    if (deduct) {
      for (final l in lines) {
        keep.add(StockRepository.shiftMoveId(l.id));
        if (await stock.putShiftUse(w, line: l, date: state.date)) {
          touchedItems.add(l.itemId);
        }
      }
    }
    // Dòng giữ nguyên mặt hàng (sửa ca chỉ tái dùng dòng cùng mặt hàng; gộp
    // mặt hàng đổi cả dòng lẫn phiếu), nên chỉ cần hủy phiếu không còn dùng.
    for (final m in existing) {
      if (keep.contains(m.id)) continue;
      await stock.voidMove(w, m.id);
      touchedItems.add(m.itemId);
    }
    for (final itemId in touchedItems) {
      await stock.refreshItem(w, itemId);
    }
  }

  // ================================================================ Mốc 23h

  /// Chốt cuối ngày (gọi khi mở app, khi app trở lại nền trước, và lúc 23h).
  /// Ca tương lai lỡ ở Đang làm luôn được sửa về Chưa làm (hoàn kho); phần
  /// chốt ngày chỉ chạy một lần cho mỗi mốc 23h. Trả về số ca đã đổi.
  Future<int> runDailyRollover() async {
    final now = _clock();
    final last = await _readLastRollover();
    final closed = ShiftRules.lastClosedDay(now);
    // Máy mới cài / mới kết nối (chưa chốt lần nào): chỉ ghi mốc, không dời
    // các ca cũ vừa tải về — việc đó máy đang dùng đã làm hằng ngày.
    final closeDay = last != null && Day.before(last, closed);

    final open = await (db.select(db.shifts)
          ..where((s) =>
              s.deleted.equals(false) &
              s.status.isInValues([ShiftStatus.planned, ShiftStatus.inProgress])))
        .get();
    final result = ShiftRules.rollover(
        shifts: open.map(stateOf), now: now, closeDay: closeDay);

    if (result.ops.isNotEmpty) {
      await _run(result.ops);
    }
    if (closeDay) await _writeLastRollover(closed);
    return result.ops.length;
  }

  /// Trạng thái ca chỉ lưu trên từng máy; máy khác suy ra từ nhắc `ke_hoach`
  /// (đang chờ = Chưa làm). Nếu hai thứ lệch nhau (ca Đã làm mà nhắc vẫn chờ,
  /// hoặc ngược lại) thì máy khác thấy ca đã làm thành Chưa làm rồi dời sang
  /// hôm nay. Sửa nhắc theo trạng thái trên máy này rồi để đồng bộ đẩy đi.
  /// Trả số ca đã sửa.
  Future<int> reconcilePlans() async {
    final rows = await (db.select(db.shifts)
          ..where((s) => s.deleted.equals(false)))
        .get();
    if (rows.isEmpty) return 0;
    final plans = {
      for (final r in await (db.select(db.reminders)
            ..where((r) => r.type.equals(ReminderType.keHoach)))
          .get())
        r.id: r,
    };
    bool waiting(String id) {
      final p = plans[planId(id)];
      return p != null && !p.deleted && p.status == ReminderStatus.cho;
    }

    final fix = [
      for (final s in rows)
        if (s.status.isPending != waiting(s.id)) s,
    ];
    if (fix.isEmpty) return 0;
    await writes.run((w) async {
      for (final s in fix) {
        await _syncPlan(w, s);
      }
    });
    return fix.length;
  }

  /// Ca dự kiến lỡ đã bị trừ kho → hoàn lại (bản 110).
  Future<int> repairStock() async {
    final moves = await (db.select(db.stockMoves)
          ..where((m) =>
              m.type.equalsValue(StockMoveType.xuat) & m.deleted.equals(false)))
        .get();
    final ids = {
      for (final m in moves)
        if (StockSource.isShift(m.source)) m.source!,
    };
    var fixed = 0;
    for (final id in ids) {
      final row = await (db.select(db.shifts)..where((s) => s.id.equals(id)))
          .getSingleOrNull();
      final dead = row == null || row.deleted;
      if (dead || !ShiftRules.deductsStock(stateOf(row))) {
        await writes.run((w) async {
          if (dead) {
            final orphan = moves.where((m) => m.source == id).toList();
            for (final m in orphan) {
              await stock.voidMove(w, m.id);
            }
            for (final itemId in {for (final m in orphan) m.itemId}) {
              await stock.refreshItem(w, itemId);
            }
          } else {
            await _syncStock(w, id);
          }
        });
        fixed++;
      }
    }
    return fixed;
  }

  Future<DateTime?> _readLastRollover() async {
    final row = await (db.select(db.settings)
          ..where((s) => s.id.equals(lastRolloverKey)))
        .getSingleOrNull();
    if (row == null) return null;
    return DateTime.tryParse(jsonDecode(row.value) as String);
  }

  Future<void> _writeLastRollover(DateTime day) =>
      db.into(db.settings).insertOnConflictUpdate(SettingsCompanion.insert(
            id: lastRolloverKey,
            value: jsonEncode(Day.of(day).toIso8601String().substring(0, 10)),
            updatedAt: Value(DateTime.now()),
          ));
}
