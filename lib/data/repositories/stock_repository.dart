import 'package:drift/drift.dart';

import '../../domain/models/farm_enums.dart';
import '../../domain/models/item_image.dart';
import '../../domain/models/stock_item.dart' show StockKind;
import '../../domain/services/day.dart';
import '../../domain/services/stock_ledger.dart';
import '../local/app_database.dart';
import '../local/id_gen.dart';
import 'undo_repository.dart';

class InsufficientStockException implements Exception {
  const InsufficientStockException({
    required this.itemId,
    required this.itemName,
    required this.available,
    required this.requested,
  });

  final String itemId;
  final String itemName;
  final double available;
  final double requested;

  @override
  String toString() =>
      'Không đủ "$itemName": còn $available, cần $requested';
}

/// Mặt hàng đang nằm trong ca làm → không xóa được.
class ItemInUseException implements Exception {
  const ItemInUseException({required this.itemName, required this.shifts});

  final String itemName;
  final int shifts;

  @override
  String toString() => '"$itemName" đang dùng trong $shifts ca làm. '
      'Hãy gộp vào mặt hàng khác hoặc sửa các ca đó trước.';
}

/// Thông tin sửa được của mặt hàng (form Thêm/Sửa).
class ItemFields {
  const ItemFields({
    required this.name,
    required this.unit,
    this.groupName,
    this.minStock = 0,
    this.composition,
    this.usage,
    this.phiDays,
    this.doseQty,
    this.doseUnit,
    this.waterL,
    this.note,
  });

  final String name;
  final String unit;
  final String? groupName;
  final double minStock;
  final String? composition;
  final String? usage;
  final int? phiDays;
  final double? doseQty;
  final String? doseUnit;
  final double? waterL;
  final String? note;
}

class StockRepository {
  StockRepository(this.db, this.undo, {String Function()? newId})
      : _newId = newId ?? IdGen.next;

  final AppDatabase db;
  final UndoRepository undo;
  final String Function() _newId;

  // ================================================================ Đọc

  Stream<List<ItemRow>> watchItems(StockKind kind) => (db.select(db.items)
        ..where((i) => i.kind.equalsValue(kind) & i.deleted.equals(false))
        ..orderBy([(i) => OrderingTerm.asc(i.name)]))
      .watch();

  Future<ItemRow> item(String id) =>
      (db.select(db.items)..where((i) => i.id.equals(id))).getSingle();

  /// Lịch sử nhập/xuất của mặt hàng (mới nhất trước).
  Stream<List<StockMoveRow>> watchMoves(String itemId) =>
      (db.select(db.stockMoves)
            ..where((m) => m.itemId.equals(itemId) & m.deleted.equals(false))
            ..orderBy([
              (m) => OrderingTerm.desc(m.date),
              (m) => OrderingTerm.desc(m.createdAt),
            ]))
          .watch();

  /// Tính sổ kho từ phiếu (tùy chọn bỏ qua phiếu của một ca).
  Future<LedgerResult> ledger(String itemId, {String? excludeShiftId}) async {
    final q = db.select(db.stockMoves)
      ..where((m) => m.itemId.equals(itemId) & m.deleted.equals(false));
    if (excludeShiftId != null) {
      q.where((m) => m.source.isNull() | m.source.equals(excludeShiftId).not());
    }
    final rows = await q.get();
    return StockLedger.compute(rows.map(toLedgerMove));
  }

  static LedgerMove toLedgerMove(StockMoveRow m) => LedgerMove(
        id: m.id,
        date: m.date,
        type: m.type,
        qty: m.qty,
        unitCost: m.unitCost,
        source: m.source,
        seq: m.createdAt.microsecondsSinceEpoch,
      );

  // ================================================================ Ghi

  Future<String> createItem({
    required StockKind kind,
    required String name,
    required String unit,
    String? groupName,
    double minStock = 0,
    String? composition,
    String? usage,
    double? doseQty,
    String? doseUnit,
    String? note,
    int? phiDays,
    double? waterL,
    // "Số lượng nhập" ban đầu → phiếu nhập `nhap_moi` (bản 200).
    double? initialQty,
    double? initialPrice,
    DateTime? initialDate,
    // Ảnh chọn ngay trong form thêm mặt hàng (JSON như `ItemImage.toJson`).
    List<Object?> images = const [],
  }) {
    return undo.record('Thêm ${kind.label} "$name"', (w) async {
      final id = _newId();
      await w.upsert(
        db.items,
        id,
        ItemsCompanion.insert(
          id: id,
          kind: kind,
          name: name.trim(),
          unit: unit,
          groupName: Value(groupName),
          minStock: Value(minStock),
          composition: Value(composition),
          usage: Value(usage),
          doseQty: Value(doseQty),
          doseUnit: Value(doseUnit),
          note: Value(note),
          phiDays: Value(phiDays),
          waterL: Value(waterL),
          images: Value(images),
        ),
      );
      if (initialQty != null && initialQty > 0) {
        await _insertMove(
          w,
          itemId: id,
          type: StockMoveType.nhap,
          date: initialDate ?? DateTime.now(),
          qty: initialQty,
          unitCost: initialPrice,
          source: StockSource.nhapMoi,
          note: 'Nhập mới',
        );
      }
      await refreshItem(w, id);
      return id;
    });
  }

  /// Nhập / xuất bấm tay (source `tay`). Xuất không được vượt tồn.
  Future<String> addMove({
    required String itemId,
    required StockMoveType type,
    required DateTime date,
    required double qty,
    double? unitCost,
    String? note,
  }) async {
    if (type == StockMoveType.dieuChinh) {
      throw ArgumentError('Kiểm kê dùng adjustTo().');
    }
    if (qty <= 0) throw ArgumentError.value(qty, 'qty', 'phải > 0');
    final it = await item(itemId);
    return undo.record('${type.label} "${it.name}"', (w) async {
      final r = await ledger(itemId);
      if (type == StockMoveType.xuat && qty > r.quantity + 1e-9) {
        throw InsufficientStockException(
          itemId: itemId,
          itemName: it.name,
          available: r.quantity,
          requested: qty,
        );
      }
      final id = await _insertMove(
        w,
        itemId: itemId,
        type: type,
        date: date,
        qty: qty,
        unitCost: type == StockMoveType.xuat ? r.avgCost : unitCost,
        source: StockSource.tay,
        note: note,
      );
      await refreshItem(w, itemId);
      return id;
    });
  }

  /// Kiểm kê: ghi phiếu `dieu_chinh` với qty = [actual] − tồn sổ sách.
  /// Trả về null nếu không chênh lệch.
  Future<String?> adjustTo({
    required String itemId,
    required double actual,
    required DateTime date,
    String? note,
  }) async {
    if (actual < 0) throw ArgumentError.value(actual, 'actual', 'phải ≥ 0');
    final it = await item(itemId);
    return undo.record('Kiểm kê "${it.name}"', (w) async {
      final r = await ledger(itemId);
      final delta = actual - r.quantity;
      if (delta.abs() < 1e-9) return null;
      final id = await _insertMove(
        w,
        itemId: itemId,
        type: StockMoveType.dieuChinh,
        date: date,
        qty: delta,
        unitCost: r.avgCost,
        source: StockSource.tay,
        note: note,
      );
      await refreshItem(w, itemId);
      return id;
    });
  }

  Future<void> deleteMove(String moveId) async {
    final m = await (db.select(db.stockMoves)
          ..where((x) => x.id.equals(moveId)))
        .getSingle();
    if (StockSource.isShift(m.source)) {
      throw ArgumentError('Phiếu của ca: sửa/xóa ca để thay đổi.');
    }
    await undo.record('Xóa phiếu ${m.type.label}', (w) async {
      await voidMove(w, moveId);
      await refreshItem(w, m.itemId);
    });
  }

  /// Gộp [fromId] vào [intoId]: chuyển TOÀN BỘ phiếu, dòng vật tư trong ca và
  /// dòng công thức sang mặt hàng đích, xóa mềm mặt hàng nguồn, rồi tính lại
  /// bình quân theo đúng thời gian.
  Future<void> merge({required String fromId, required String intoId}) async {
    if (fromId == intoId) return;
    final from = await item(fromId);
    final into = await item(intoId);
    if (from.kind != into.kind) {
      throw ArgumentError('Chỉ gộp cùng loại (${from.kind.label}).');
    }
    await undo.record('Gộp "${from.name}" vào "${into.name}"', (w) async {
      final moves = await (db.select(db.stockMoves)
            ..where((m) => m.itemId.equals(fromId)))
          .get();
      for (final m in moves) {
        await w.patch(db.stockMoves, m.id, StockMovesCompanion(
          itemId: Value(intoId),
          updatedAt: Value(DateTime.now()),
        ));
      }
      final lines = await (db.select(db.shiftItems)
            ..where((m) => m.itemId.equals(fromId)))
          .get();
      for (final m in lines) {
        await w.patch(db.shiftItems, m.id, ShiftItemsCompanion(
          itemId: Value(intoId),
          updatedAt: Value(DateTime.now()),
        ));
      }
      for (final r in await db.select(db.recipes).get()) {
        var changed = false;
        final next = [
          for (final l in r.lines)
            if (l is Map && l['itemId'] == fromId)
              (() {
                changed = true;
                return {...l.cast<String, Object?>(), 'itemId': intoId};
              })()
            else
              l,
        ];
        if (changed) {
          await w.patch(db.recipes, r.id, RecipesCompanion(
            lines: Value(next),
            updatedAt: Value(DateTime.now()),
          ));
        }
      }
      await w.patch(db.items, fromId, ItemsCompanion(
        deleted: const Value(true),
        note: Value([
          if (from.note != null && from.note!.isNotEmpty) from.note!,
          'Đã gộp vào "${into.name}"',
        ].join(' · ')),
        updatedAt: Value(DateTime.now()),
      ));
      await refreshItem(w, fromId);
      await refreshItem(w, intoId);
    });
  }

  /// Theo dõi một hàng mặt hàng (form Sửa, ảnh). null nếu đã xóa.
  Stream<ItemRow?> watchItem(String id) => (db.select(db.items)
        ..where((i) => i.id.equals(id) & i.deleted.equals(false)))
      .watchSingleOrNull();

  /// Sửa thông tin mặt hàng (không đổi loại, không đụng tồn/giá vốn).
  Future<void> updateItem(String id, ItemFields f) async {
    await item(id); // báo lỗi nếu không có
    await undo.record('Sửa "${f.name.trim()}"', (w) async {
      await w.patch(db.items, id, ItemsCompanion(
        name: Value(f.name.trim()),
        unit: Value(f.unit.trim()),
        groupName: Value(_blankToNull(f.groupName)),
        minStock: Value(f.minStock),
        composition: Value(_blankToNull(f.composition)),
        usage: Value(_blankToNull(f.usage)),
        phiDays: Value(f.phiDays),
        doseQty: Value(f.doseQty),
        doseUnit: Value(_blankToNull(f.doseUnit)),
        waterL: Value(f.waterL),
        note: Value(_blankToNull(f.note)),
        updatedAt: Value(DateTime.now()),
      ));
    });
  }

  /// Số ca (chưa xóa) đang dùng mặt hàng.
  Future<int> shiftUseCount(String itemId) async {
    final rows = await db.customSelect(
      'SELECT COUNT(DISTINCT m.shift_id) AS n FROM shift_items m '
      'JOIN shifts s ON s.id = m.shift_id '
      'WHERE m.item_id = ? AND m.deleted = 0 AND s.deleted = 0',
      variables: [Variable.withString(itemId)],
      readsFrom: {db.shiftItems, db.shifts},
    ).getSingle();
    return rows.read<int>('n');
  }

  /// Xóa mềm mặt hàng và các phiếu nhập/kiểm kê bấm tay của nó.
  /// Mặt hàng đang có trong ca → không xóa (phải gộp hoặc sửa ca trước).
  Future<void> deleteItem(String id) async {
    final it = await item(id);
    final used = await shiftUseCount(id);
    if (used > 0) throw ItemInUseException(itemName: it.name, shifts: used);
    await undo.record('Xóa "${it.name}"', (w) async {
      final moves = await (db.select(db.stockMoves)
            ..where((m) => m.itemId.equals(id) & m.deleted.equals(false)))
          .get();
      for (final m in moves) {
        await voidMove(w, m.id);
      }
      await w.patch(db.items, id, ItemsCompanion(
        deleted: const Value(true),
        updatedAt: Value(DateTime.now()),
      ));
    });
  }

  // ---------------------------------------------------------------- Ảnh

  /// Thêm ảnh (dữ liệu ảnh đã nằm sẵn trong `image_blobs`): 1 bước Hoàn tác.
  Future<void> addImages(String itemId, List<ItemImage> images) async {
    if (images.isEmpty) return;
    final it = await item(itemId);
    await undo.record('Thêm ${images.length} ảnh "${it.name}"', (w) async {
      final cur = await item(itemId);
      await w.patch(db.items, itemId, ItemsCompanion(
        images: Value([
          ...cur.images,
          for (final i in images) i.toJson(),
        ]),
        updatedAt: Value(DateTime.now()),
      ));
    });
  }

  /// Đổi nhãn / tên file của một ảnh.
  Future<void> updateImage(String itemId, ItemImage image) =>
      _editImages(itemId, 'Sửa ảnh "${image.name}"', (list) => [
            for (final i in list) i.id == image.id ? image : i,
          ]);

  /// Gỡ ảnh khỏi mặt hàng (Hoàn tác được; dữ liệu ảnh giữ lại trên máy).
  Future<void> removeImage(String itemId, String imageId) =>
      _editImages(itemId, 'Xóa ảnh', (list) => [
            for (final i in list)
              if (i.id != imageId) i,
          ]);

  Future<void> _editImages(String itemId, String label,
      List<ItemImage> Function(List<ItemImage>) edit) async {
    await undo.record(label, (w) async {
      final cur = await item(itemId);
      final next = edit(ItemImage.listFrom(cur.images));
      await w.patch(db.items, itemId, ItemsCompanion(
        images: Value([for (final i in next) i.toJson()]),
        updatedAt: Value(DateTime.now()),
      ));
    });
  }

  static String? _blankToNull(String? s) =>
      s == null || s.trim().isEmpty ? null : s.trim();

  // ================================================================ Nội bộ

  Future<String> _insertMove(
    UndoWriter w, {
    required String itemId,
    required StockMoveType type,
    required DateTime date,
    required double qty,
    double? unitCost,
    String? source,
    String? note,
    String? id,
  }) async {
    final mid = id ?? _newId();
    await w.upsert(
      db.stockMoves,
      mid,
      StockMovesCompanion.insert(
        id: mid,
        itemId: itemId,
        date: Day.of(date),
        type: type,
        qty: qty,
        unitCost: Value(unitCost),
        source: Value(source),
        note: Value(note),
        createdAt: Value(DateTime.now()),
      ),
    );
    return mid;
  }

  /// Id phiếu xuất theo ca của một dòng `shift_items` (bản PWA: `sm_<id>`).
  static String shiftMoveId(String shiftItemId) => 'sm_$shiftItemId';

  /// Tổng số lượng nằm trong các ca Chưa làm theo từng mặt hàng
  /// ("lượng dự kiến dùng", chưa trừ kho).
  Future<Map<String, double>> plannedUsage() async {
    final rows = await db.customSelect(
      'SELECT m.item_id AS item, SUM(m.qty) AS q FROM shift_items m '
      'JOIN shifts s ON s.id = m.shift_id '
      "WHERE m.deleted = 0 AND s.deleted = 0 AND s.status = 'planned' "
      'GROUP BY m.item_id',
      readsFrom: {db.shiftItems, db.shifts},
    ).get();
    return {
      for (final r in rows)
        r.read<String>('item'): (r.data['q'] as num).toDouble(),
    };
  }

  /// Ghi (hoặc khôi phục) phiếu xuất của một dòng phân thuốc / vật tư:
  /// id `sm_<dòng>`, type xuat, source = id ca, giá = unitCostSnap.
  /// Trả về true nếu có thay đổi.
  Future<bool> putShiftUse(
    UndoWriter w, {
    required ShiftItemRow line,
    required DateTime date,
  }) async {
    final id = shiftMoveId(line.id);
    final old = await (db.select(db.stockMoves)..where((m) => m.id.equals(id)))
        .getSingleOrNull();
    final cost = line.unitCostSnap ??
        (await ledger(line.itemId, excludeShiftId: line.shiftId)).avgCost;
    final note = 'Ca ${_dmy(date)}';
    if (old != null &&
        !old.deleted &&
        old.itemId == line.itemId &&
        (old.qty - line.qty).abs() < 1e-9 &&
        old.unitCost == cost &&
        Day.same(old.date, date) &&
        old.source == line.shiftId) {
      return false;
    }
    await w.upsert(
      db.stockMoves,
      id,
      StockMovesCompanion(
        id: Value(id),
        itemId: Value(line.itemId),
        type: const Value(StockMoveType.xuat),
        qty: Value(line.qty),
        unitCost: Value(cost),
        date: Value(Day.of(date)),
        source: Value(line.shiftId),
        note: Value(note),
        deleted: const Value(false),
        createdAt: Value(old?.createdAt ?? DateTime.now()),
        updatedAt: Value(DateTime.now()),
      ),
    );
    return true;
  }

  /// Hoàn kho: xóa MỀM phiếu xuất (giữ hàng để đồng bộ việc xóa lên Sheets).
  Future<void> voidMove(UndoWriter w, String moveId) => w.patch(
        db.stockMoves,
        moveId,
        StockMovesCompanion(
          deleted: const Value(true),
          updatedAt: Value(DateTime.now()),
        ),
      );

  static String _dmy(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  /// Tính lại bộ nhớ đệm tồn / bình quân và giá / ngày nhập gần nhất.
  Future<void> refreshItem(UndoWriter w, String itemId) async {
    final r = await ledger(itemId);
    await w.patch(
      db.items,
      itemId,
      ItemsCompanion(
        qtyOnHand: Value(r.quantity),
        avgCost: Value(r.avgCost),
        price: r.lastPurchasePrice == null
            ? const Value.absent()
            : Value(r.lastPurchasePrice),
        lastInDate: r.lastPurchaseDate == null
            ? const Value.absent()
            : Value(r.lastPurchaseDate),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }
}
