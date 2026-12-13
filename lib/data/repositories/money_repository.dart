import 'package:drift/drift.dart';

import '../../domain/models/farm_enums.dart';
import '../../domain/services/day.dart';
import '../local/app_database.dart';
import '../local/id_gen.dart';
import 'undo_repository.dart';

/// Nội dung form Chi phí khác.
class ExpenseInput {
  const ExpenseInput({
    required this.date,
    required this.category,
    required this.amount,
    this.name,
    this.note,
    this.seasonId,
  });

  final DateTime date;
  final ExpenseCategory category;
  final int amount;
  final String? name;
  final String? note;
  final String? seasonId;
}

/// Một hạng trong form đợt thu hoạch.
class GradeInput {
  const GradeInput(this.grade, this.kg, this.pricePerKg);

  final HarvestGrade grade;
  final double kg;
  final int pricePerKg;
}

class HarvestInput {
  const HarvestInput({
    required this.seasonId,
    required this.date,
    this.cycleId,
    this.note,
    this.grades = const [],
  });

  final String? seasonId;
  final DateTime date;
  final String? cycleId;
  final String? note;
  final List<GradeInput> grades;
}

class MoneyException implements Exception {
  const MoneyException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Trả công, chi phí khác và thu hoạch. Mọi ghi đi qua `undo.record`.
class MoneyRepository {
  MoneyRepository(this.db, this.undo, {String Function()? newId})
      : _newId = newId ?? IdGen.next;

  final AppDatabase db;
  final UndoRepository undo;
  final String Function() _newId;

  // ============================================================ Trả công

  /// Trả công cho [worker]: tích các ngày công [laborIds] (chưa trả) và/hoặc
  /// trả nợ riêng [debt]. Tổng = công đã tích + nợ riêng.
  Future<String> pay({
    required String worker,
    required DateTime date,
    List<String> laborIds = const [],
    int debt = 0,
    String? note,
  }) async {
    if (debt < 0) throw const MoneyException('Số tiền trả nợ không hợp lệ.');
    final rows = await _laborRows(laborIds);
    for (final l in rows) {
      if (l.worker != worker) {
        throw const MoneyException('Ngày công không thuộc người này.');
      }
      if ((l.paidBy ?? '').isNotEmpty) {
        throw const MoneyException('Có ngày công đã được trả.');
      }
    }
    final sum = rows.fold<int>(0, (s, l) => s + l.amount) + debt;
    if (sum <= 0) throw const MoneyException('Chưa chọn khoản nào để trả.');
    final dates = await _dates(rows);
    return undo.record('Trả công $worker', (w) async {
      final id = _newId();
      await w.upsert(
        db.payments,
        id,
        PaymentsCompanion.insert(
          id: id,
          worker: worker,
          type: PaymentType.tra,
          date: Day.of(date),
          amount: sum,
          note: Value(_blank(note)),
          periodFrom: Value(dates?.$1),
          periodTo: Value(dates?.$2),
          debt: Value(debt),
        ),
      );
      for (final l in rows) {
        await w.patch(db.labor, l.id, LaborCompanion(paidBy: Value(id)));
      }
      return id;
    });
  }

  /// Sửa phiếu: ngày, ghi chú, nợ riêng và tập ngày công được trả.
  Future<void> updatePayment(
    String id, {
    required DateTime date,
    required List<String> laborIds,
    required int debt,
    String? note,
  }) async {
    final p = await _payment(id);
    final newRows = await _laborRows(laborIds);
    for (final l in newRows) {
      final by = l.paidBy ?? '';
      if (l.worker != p.worker || (by.isNotEmpty && by != id)) {
        throw const MoneyException('Ngày công không hợp lệ.');
      }
    }
    final sum = newRows.fold<int>(0, (s, l) => s + l.amount) + debt;
    if (sum <= 0) throw const MoneyException('Chưa chọn khoản nào để trả.');
    final old = await (db.select(db.labor)
          ..where((l) => l.paidBy.equals(id) & l.deleted.equals(false)))
        .get();
    final dates = await _dates(newRows);
    await undo.record('Sửa phiếu trả ${p.worker}', (w) async {
      for (final l in old) {
        if (!laborIds.contains(l.id)) {
          await w.patch(db.labor, l.id, const LaborCompanion(paidBy: Value(null)));
        }
      }
      for (final l in newRows) {
        await w.patch(db.labor, l.id, LaborCompanion(paidBy: Value(id)));
      }
      await w.patch(
        db.payments,
        id,
        PaymentsCompanion(
          date: Value(Day.of(date)),
          amount: Value(sum),
          debt: Value(debt),
          note: Value(_blank(note)),
          periodFrom: Value(dates?.$1),
          periodTo: Value(dates?.$2),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  /// Xóa phiếu: các ngày công đã trả tự mở lại thành chưa trả.
  Future<void> deletePayment(String id) async {
    final p = await _payment(id);
    final paid = await (db.select(db.labor)
          ..where((l) => l.paidBy.equals(id) & l.deleted.equals(false)))
        .get();
    await undo.record('Xóa phiếu trả ${p.worker}', (w) async {
      for (final l in paid) {
        await w.patch(db.labor, l.id, const LaborCompanion(paidBy: Value(null)));
      }
      await w.delete(db.payments, id);
    });
  }

  Future<PaymentRow> _payment(String id) =>
      (db.select(db.payments)..where((p) => p.id.equals(id))).getSingle();

  Future<List<LaborRow>> _laborRows(List<String> ids) async {
    if (ids.isEmpty) return const [];
    return (db.select(db.labor)
          ..where((l) => l.id.isIn(ids) & l.deleted.equals(false)))
        .get();
  }

  /// Ngày công sớm nhất / muộn nhất (theo ngày ca) để ghi kỳ của phiếu.
  Future<(DateTime, DateTime)?> _dates(List<LaborRow> rows) async {
    if (rows.isEmpty) return null;
    final shifts = await (db.select(db.shifts)
          ..where((s) => s.id.isIn(rows.map((l) => l.shiftId).toList())))
        .get();
    if (shifts.isEmpty) return null;
    final ds = [for (final s in shifts) Day.of(s.date)]..sort();
    return (ds.first, ds.last);
  }

  // ======================================================== Chi phí khác

  Future<String> addExpense(ExpenseInput e) {
    _checkExpense(e);
    return undo.record('Thêm chi phí ${e.category.label}', (w) async {
      final id = _newId();
      await w.upsert(
        db.expenses,
        id,
        ExpensesCompanion.insert(
          id: id,
          date: Day.of(e.date),
          category: e.category,
          amount: e.amount,
          name: Value(_blank(e.name)),
          seasonId: Value(e.seasonId),
          note: Value(_blank(e.note)),
        ),
      );
      return id;
    });
  }

  Future<void> updateExpense(String id, ExpenseInput e) async {
    _checkExpense(e);
    await (db.select(db.expenses)..where((x) => x.id.equals(id))).getSingle();
    await undo.record('Sửa chi phí ${e.category.label}', (w) async {
      await w.patch(
        db.expenses,
        id,
        ExpensesCompanion(
          date: Value(Day.of(e.date)),
          category: Value(e.category),
          amount: Value(e.amount),
          name: Value(_blank(e.name)),
          seasonId: Value(e.seasonId),
          note: Value(_blank(e.note)),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  Future<void> deleteExpense(String id) async {
    final e = await (db.select(db.expenses)..where((x) => x.id.equals(id)))
        .getSingle();
    await undo.record('Xóa chi phí ${e.category.label}',
        (w) => w.delete(db.expenses, id));
  }

  static void _checkExpense(ExpenseInput e) {
    if (e.amount <= 0) throw const MoneyException('Nhập số tiền lớn hơn 0.');
  }

  // ========================================================= Thu hoạch

  /// Số đợt kế tiếp trong vụ [seasonId].
  Future<int> nextBatchNo(String? seasonId) async {
    final q = db.selectOnly(db.harvestBatches)
      ..addColumns([db.harvestBatches.batchNo.max()])
      ..where(db.harvestBatches.deleted.equals(false) &
          (seasonId == null
              ? db.harvestBatches.seasonId.isNull()
              : db.harvestBatches.seasonId.equals(seasonId)));
    final max = await q.map((r) => r.read(db.harvestBatches.batchNo.max())).getSingle();
    return (max ?? 0) + 1;
  }

  Future<String> addHarvest(HarvestInput h) async {
    _checkHarvest(h);
    final no = await nextBatchNo(h.seasonId);
    return undo.record('Thêm đợt thu hoạch $no', (w) async {
      final id = _newId();
      await w.upsert(
        db.harvestBatches,
        id,
        HarvestBatchesCompanion.insert(
          id: id,
          seasonId: Value(h.seasonId),
          batchNo: no,
          date: Day.of(h.date),
          cycleId: Value(h.cycleId),
          note: Value(_blank(h.note)),
        ),
      );
      await _writeGrades(w, id, h.grades);
      return id;
    });
  }

  Future<void> updateHarvest(String id, HarvestInput h) async {
    _checkHarvest(h);
    final b = await (db.select(db.harvestBatches)..where((x) => x.id.equals(id)))
        .getSingle();
    await undo.record('Sửa đợt thu hoạch ${b.batchNo}', (w) async {
      await w.patch(
        db.harvestBatches,
        id,
        HarvestBatchesCompanion(
          date: Value(Day.of(h.date)),
          cycleId: Value(h.cycleId),
          note: Value(_blank(h.note)),
          updatedAt: Value(DateTime.now()),
        ),
      );
      final old = await (db.select(db.harvestGrades)
            ..where((g) => g.batchId.equals(id) & g.deleted.equals(false)))
          .get();
      for (final g in old) {
        await w.delete(db.harvestGrades, g.id);
      }
      await _writeGrades(w, id, h.grades);
    });
  }

  Future<void> deleteHarvest(String id) async {
    final b = await (db.select(db.harvestBatches)..where((x) => x.id.equals(id)))
        .getSingle();
    final grades = await (db.select(db.harvestGrades)
          ..where((g) => g.batchId.equals(id) & g.deleted.equals(false)))
        .get();
    await undo.record('Xóa đợt thu hoạch ${b.batchNo}', (w) async {
      for (final g in grades) {
        await w.delete(db.harvestGrades, g.id);
      }
      await w.delete(db.harvestBatches, id);
    });
  }

  Future<void> _writeGrades(
      UndoWriter w, String batchId, List<GradeInput> grades) async {
    for (final g in grades) {
      if (g.kg <= 0) continue;
      final gid = _newId();
      await w.upsert(
        db.harvestGrades,
        gid,
        HarvestGradesCompanion.insert(
          id: gid,
          batchId: batchId,
          grade: g.grade,
          kg: g.kg,
          pricePerKg: Value(g.pricePerKg),
        ),
      );
    }
  }

  static void _checkHarvest(HarvestInput h) {
    if (!h.grades.any((g) => g.kg > 0)) {
      throw const MoneyException('Nhập sản lượng (kg) ít nhất một hạng.');
    }
  }

  static String? _blank(String? s) {
    final t = s?.trim();
    return t == null || t.isEmpty ? null : t;
  }
}
