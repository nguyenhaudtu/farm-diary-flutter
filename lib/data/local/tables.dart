// Schema Drift (SQLite) — nguồn dữ liệu duy nhất, offline-first.
//
// 17 bảng ĐỒNG BỘ khớp 100% tên bảng / tên trường của `Code12.gs`
// (Drift tự đổi camelCase → snake_case cho tên CỘT SQLite; tầng đồng bộ
// dùng tên trường gốc). Mọi bảng đồng bộ có `id, updatedAt, syncedAt,
// deleted` (xóa mềm). Một số cột ghi chú "cục bộ" chỉ dùng trên máy, không
// gửi lên Sheets.
//
// Bảng cục bộ: plot_tree_groups (số cây theo tuổi), outbox (hàng đợi đồng
// bộ), undo_steps / undo_entries (Hoàn tác).
//
// Quy ước:
// - Khóa chính TEXT `id` sinh ở máy. KHÔNG dùng khóa ngoại: Hoàn tác khôi
//   phục từng hàng bằng INSERT OR REPLACE; toàn vẹn do repository đảm bảo.
// - Ngày theo lịch lưu ở 00:00 giờ địa phương (+7); tầng đồng bộ đổi sang
//   `YYYY-MM-DD`.
// - Danh mục lưu theo MÃ của bản PWA (xem farm_enums.dart).
import 'package:drift/drift.dart';

import '../../domain/models/shift.dart' show ShiftStatus;
import 'converters.dart';

mixin HasId on Table {
  TextColumn get id => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Trường đồng bộ chung + `createdAt` (cục bộ, thứ tự nhập liệu).
mixin Synced on Table {
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  /// Lần cuối đẩy lên Sheets thành công (null = chưa đồng bộ).
  DateTimeColumn get syncedAt => dateTime().nullable()();

  /// Xóa mềm.
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
}

// ================================================================= settings

/// `settings`: `value` (JSON). id = khóa. Khóa `ui.*`, `sys.*` chỉ cục bộ.
@DataClassName('SettingRow')
class Settings extends Table with HasId, Synced {
  TextColumn get value => text()();
}

// ==================================================================== Vườn

/// `plots`: name, areaHa, treeCount, note.
@DataClassName('PlotRow')
class Plots extends Table with HasId, Synced {
  TextColumn get name => text()();
  RealColumn get areaHa => real().nullable()();
  IntColumn get treeCount => integer().nullable()();
  TextColumn get note => text().nullable()();
}

/// CỤC BỘ: số cây theo năm trồng trong từng lô.
@DataClassName('PlotTreeGroupRow')
@TableIndex(name: 'idx_tree_groups_plot', columns: {#plotId})
class PlotTreeGroups extends Table with HasId, Synced {
  TextColumn get plotId => text()();
  IntColumn get plantedYear => integer()();
  IntColumn get treeCount => integer()();
  TextColumn get variety => text().nullable()();
}

/// `seasons`: name, startDate, endDate, note.
@DataClassName('SeasonRow')
class Seasons extends Table with HasId, Synced {
  TextColumn get name => text()();
  DateTimeColumn get startDate => dateTime().nullable()();
  DateTimeColumn get endDate => dateTime().nullable()();
  TextColumn get note => text().nullable()();
}

/// `cycles`: chu kỳ ra hoa. bloomStartDate → ngày làm bông,
/// pollinationDate → tuổi trái (thu hoạch +105…120 ngày).
@DataClassName('CycleRow')
@TableIndex(name: 'idx_cycles_plot', columns: {#plotId, #seasonId})
class Cycles extends Table with HasId, Synced {
  TextColumn get plotId => text().nullable()();
  TextColumn get seasonId => text().nullable()();
  DateTimeColumn get bloomStartDate => dateTime().nullable()();
  DateTimeColumn get pollinationDate => dateTime().nullable()();
  TextColumn get note => text().nullable()();
}

// ====================================================================== Kho

/// `items`: Phân thuốc / Vật tư.
///
/// `price` = giá nhập gần nhất, `lastInDate` = ngày nhập gần nhất.
/// `qtyOnHand`, `avgCost` (cục bộ) là bộ nhớ đệm do StockRepository tính lại
/// từ `stock_moves` (bình quân gia quyền) — không sửa tay.
@DataClassName('ItemRow')
@TableIndex(name: 'idx_items_kind', columns: {#kind, #name})
class Items extends Table with HasId, Synced {
  TextColumn get kind => text().map(Conv.stockKind)();
  TextColumn get name => text()();

  /// Trường `group` (SQL: cột "group").
  TextColumn get groupName => text().named('group').nullable()();
  TextColumn get unit => text()();
  RealColumn get price => real().nullable()();
  TextColumn get composition => text().nullable()(); // Thành phần
  IntColumn get phiDays => integer().nullable()(); // Thời gian cách ly
  RealColumn get minStock => real().withDefault(const Constant(0))();
  TextColumn get note => text().nullable()();
  TextColumn get images => text().map(Conv.list).withDefault(const Constant('[]'))();
  DateTimeColumn get lastInDate => dateTime().nullable()();
  TextColumn get usage => text().nullable()(); // Công dụng
  RealColumn get doseQty => real().nullable()();
  TextColumn get doseUnit => text().nullable()();
  RealColumn get waterL => real().nullable()();
  TextColumn get methods => text().map(Conv.list).withDefault(const Constant('[]'))();

  // ---- cục bộ
  RealColumn get qtyOnHand => real().withDefault(const Constant(0))();
  RealColumn get avgCost => real().withDefault(const Constant(0))();
}

/// `stock_moves`: nhap | xuat | dieu_chinh.
/// - source: `nhap_moi` / `ton_dau` / `tay`, hoặc id ca (phiếu theo ca).
/// - dieu_chinh: qty = thực tế − sổ sách.
@DataClassName('StockMoveRow')
@TableIndex(name: 'idx_moves_item_date', columns: {#itemId, #date})
@TableIndex(name: 'idx_moves_source', columns: {#source})
class StockMoves extends Table with HasId, Synced {
  TextColumn get itemId => text()();
  TextColumn get type => text().map(Conv.moveType)();
  RealColumn get qty => real()();
  RealColumn get unitCost => real().nullable()();
  DateTimeColumn get date => dateTime()();
  TextColumn get source => text().nullable()();
  TextColumn get note => text().nullable()();
}

// =================================================================== Ca làm

/// `shifts`. Mỗi ca = 1 ngày; ca dài ngày là chuỗi ca (`ser`).
///
/// Trạng thái theo bản PWA: Chưa làm = có nhắc `ke_hoach` đang chờ và
/// `doing=false`; Đang làm = nhắc chờ + `doing=true`; Đã làm = hết nhắc chờ;
/// Kết thúc sớm = `som=true`. Cột `status` (cục bộ) là bản tính sẵn để truy
/// vấn nhanh, repository giữ khớp với doing/som/nhắc.
@DataClassName('ShiftRow')
@TableIndex(name: 'idx_shifts_date', columns: {#date})
@TableIndex(name: 'idx_shifts_status', columns: {#status})
class Shifts extends Table with HasId, Synced {
  DateTimeColumn get date => dateTime()();
  TextColumn get startTime => text().nullable()(); // "HH:mm"
  TextColumn get endTime => text().nullable()();
  TextColumn get stage => text().map(Conv.stage).nullable()();
  IntColumn get batchNo => integer().nullable()();

  /// Mã loại việc (WorkType.code), có thể nhiều loại.
  TextColumn get workTypes =>
      text().map(Conv.strings).withDefault(const Constant('[]'))();
  TextColumn get plotIds =>
      text().map(Conv.strings).withDefault(const Constant('[]'))();
  TextColumn get weather => text().nullable()();
  RealColumn get tempManual => real().nullable()();
  TextColumn get cycleId => text().nullable()();
  TextColumn get note => text().nullable()();
  TextColumn get images => text().map(Conv.list).withDefault(const Constant('[]'))();
  IntColumn get remindAfterDays => integer().nullable()();
  TextColumn get costSplit => text().nullable()();

  /// Tên ca (tự đặt: loại việc + phân thuốc/vật tư hoặc số phút tưới).
  TextColumn get title => text()();

  /// Nhắc theo từng loại việc: {workCode: số ngày}.
  TextColumn get remind => text().map(Conv.map).withDefault(const Constant('{}'))();
  IntColumn get waterMin => integer().nullable()();
  TextColumn get recipeId => text().nullable()();

  /// Ca mẫu.
  TextColumn get tplName => text().nullable()();

  /// Kiểu cũ: ngày kết thúc ca nhiều ngày. Bản 121+ dùng `ser`, luôn để
  /// trống khi ghi; giữ cột để tương thích dữ liệu Sheets cũ.
  DateTimeColumn get endDate => dateTime().nullable()();
  BoolColumn get doing => boolean().withDefault(const Constant(false))();

  /// Thuốc pha dư: {used, leftV, useLeft, inV…}.
  TextColumn get mix => text().map(Conv.map).nullable()();

  /// Chuỗi ca dài ngày: {id, i, n, useLeft, more}.
  TextColumn get ser => text().map(Conv.map).nullable()();
  BoolColumn get som => boolean().withDefault(const Constant(false))();

  // ---- cục bộ
  TextColumn get status => textEnum<ShiftStatus>()();
}

/// `shift_items`: phân thuốc / vật tư dùng trong ca.
/// unitCostSnap = giá BQ lúc lưu; amount = qty × unitCostSnap.
@DataClassName('ShiftItemRow')
@TableIndex(name: 'idx_shift_items', columns: {#shiftId})
class ShiftItems extends Table with HasId, Synced {
  TextColumn get shiftId => text()();
  TextColumn get itemId => text()();
  RealColumn get qty => real()();
  RealColumn get unitCostSnap => real().nullable()();
  IntColumn get amount => integer().withDefault(const Constant(0))();
}

/// `labor`: công làm trong ca.
@DataClassName('LaborRow')
@TableIndex(name: 'idx_labor_shift', columns: {#shiftId})
@TableIndex(name: 'idx_labor_worker', columns: {#worker})
class Labor extends Table with HasId, Synced {
  TextColumn get shiftId => text()();
  TextColumn get worker => text()();
  TextColumn get kind => text().map(Conv.payType)();
  RealColumn get units => real().withDefault(const Constant(1))();
  IntColumn get unitPrice => integer()();
  IntColumn get amount => integer()();
  TextColumn get note => text().nullable()();
  TextColumn get task => text().nullable()();

  // ---- cục bộ (bản PWA cũng giữ cục bộ): đã trả bởi khoản nào.
  TextColumn get paidBy => text().nullable()();
}

/// `reminders`: nhắc việc; `ke_hoach` (id `rm_<shiftId>_plan`) đánh dấu ca
/// dự kiến.
@DataClassName('ReminderRow')
@TableIndex(name: 'idx_reminders_shift', columns: {#fromShiftId})
@TableIndex(name: 'idx_reminders_due', columns: {#status, #dueDate})
class Reminders extends Table with HasId, Synced {
  TextColumn get type => text()();
  DateTimeColumn get dueDate => dateTime().nullable()();
  TextColumn get fromShiftId => text().nullable()();
  TextColumn get status => text().map(Conv.reminderStatus)();
  TextColumn get content => text().nullable()();
  TextColumn get calendarEventId => text().nullable()();
  BoolColumn get edited => boolean().withDefault(const Constant(false))();
}

/// `weather_daily` (Open-Meteo). id = ngày `YYYY-MM-DD`.
@DataClassName('WeatherDailyRow')
class WeatherDaily extends Table with HasId, Synced {
  DateTimeColumn get date => dateTime()();
  RealColumn get tmin => real().nullable()();
  RealColumn get tmax => real().nullable()();
  RealColumn get tmean => real().nullable()();
  RealColumn get rain => real().nullable()();
  TextColumn get source => text().nullable()();
  BoolColumn get isForecast => boolean().withDefault(const Constant(false))();
}

// ================================================================ Thu hoạch

/// `harvest_batches`: đợt cắt (tự đánh số).
@DataClassName('HarvestBatchRow')
@TableIndex(name: 'idx_harvest_season', columns: {#seasonId, #date})
class HarvestBatches extends Table with HasId, Synced {
  TextColumn get seasonId => text().nullable()();
  IntColumn get batchNo => integer()();
  DateTimeColumn get date => dateTime()();
  TextColumn get cycleId => text().nullable()();
  TextColumn get note => text().nullable()();
}

/// `harvest_grades`: A / B / C / Dat / Kem của một đợt.
@DataClassName('HarvestGradeRow')
@TableIndex(name: 'idx_grades_batch', columns: {#batchId})
class HarvestGrades extends Table with HasId, Synced {
  TextColumn get batchId => text()();
  TextColumn get grade => text().map(Conv.grade)();
  RealColumn get kg => real()();
  IntColumn get pricePerKg => integer().withDefault(const Constant(0))();
}

// ================================================================ Cẩm nang

/// `stage_guides`: việc gợi ý theo giai đoạn, từ ngày [fromDay] đến [toDay]
/// tính từ mốc [anchor] (vd. bloomStartDate / pollinationDate).
@DataClassName('StageGuideRow')
class StageGuides extends Table with HasId, Synced {
  TextColumn get stage => text().map(Conv.stage).nullable()();
  TextColumn get anchor => text().nullable()();
  IntColumn get fromDay => integer().nullable()();
  IntColumn get toDay => integer().nullable()();
  TextColumn get task => text().nullable()();
  TextColumn get suggestion => text().nullable()();
}

// ================================================================ Công thức

/// `recipes`: lines = [{itemId, qty}…] theo thứ tự pha.
@DataClassName('RecipeRow')
class Recipes extends Table with HasId, Synced {
  TextColumn get name => text()();
  TextColumn get kind => text().map(Conv.recipeKind)();
  TextColumn get stage => text().map(Conv.stage).nullable()();
  TextColumn get lines => text().map(Conv.list).withDefault(const Constant('[]'))();
  RealColumn get waterL => real().nullable()();
  TextColumn get method => text().nullable()();
  TextColumn get note => text().nullable()();
}

// ===================================================================== Tiền

/// `payments`: trả công (theo kỳ periodFrom–periodTo hoặc theo ngày công).
@DataClassName('PaymentRow')
@TableIndex(name: 'idx_payments_worker', columns: {#worker, #date})
class Payments extends Table with HasId, Synced {
  TextColumn get worker => text()();
  TextColumn get type => text().map(Conv.paymentType)();
  DateTimeColumn get date => dateTime()();
  IntColumn get amount => integer()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get periodFrom => dateTime().nullable()();
  DateTimeColumn get periodTo => dateTime().nullable()();

  // ---- cục bộ: phần trả nợ (không trừ vào Công còn lại).
  IntColumn get debt => integer().withDefault(const Constant(0))();
}

/// `expenses`: chi phí khác.
@DataClassName('ExpenseRow')
@TableIndex(name: 'idx_expenses_date', columns: {#date})
class Expenses extends Table with HasId, Synced {
  DateTimeColumn get date => dateTime()();
  TextColumn get category => text().map(Conv.expense)();
  TextColumn get name => text().nullable()();
  IntColumn get amount => integer()();
  TextColumn get seasonId => text().nullable()();
  TextColumn get note => text().nullable()();
}

// ===================================================================== Ảnh

/// CỤC BỘ: dữ liệu ảnh đã nén (JPEG cạnh dài ≤ 1280 px + ảnh nhỏ 320 px).
/// Bản ghi ảnh (`{id, name, tag, shotDate, local}`) nằm trong cột `images`
/// của mặt hàng / ca; `local` = id ở bảng này. Đẩy lên Drive ở giai đoạn
/// đồng bộ (`uploadedAt`, `driveId`). Không tham gia Hoàn tác: Hoàn tác chỉ
/// gỡ/khôi phục bản ghi trong `images`, dữ liệu ảnh giữ nguyên.
@DataClassName('ImageBlobRow')
class ImageBlobs extends Table with HasId {
  BlobColumn get full => blob()();
  BlobColumn get thumb => blob()();
  IntColumn get width => integer()();
  IntColumn get height => integer()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get uploadedAt => dateTime().nullable()();
  TextColumn get driveId => text().nullable()();
}

// =============================================================== Đồng bộ

/// CỤC BỘ: hàng đợi đẩy lên Sheets. Mỗi hàng bị sửa → 1 dòng (gộp theo
/// bảng + id); tầng đồng bộ đọc bản mới nhất, đẩy theo lô 200 rồi xóa dòng.
@DataClassName('OutboxRow')
class Outbox extends Table {
  IntColumn get seq => integer().autoIncrement()();
  TextColumn get targetTable => text()();
  TextColumn get rowId => text()();
  DateTimeColumn get queuedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
        {targetTable, rowId},
      ];
}

// ============================================================ Hoàn tác

/// Một bước Hoàn tác = một thao tác lưu.
@DataClassName('UndoStepRow')
class UndoSteps extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get label => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// Đã hoàn tác (nằm trong ngăn Làm lại).
  BoolColumn get undone => boolean().withDefault(const Constant(false))();
}

/// Ảnh chụp hàng trước/sau trong một bước (JSON giá trị cột thô của SQLite).
@DataClassName('UndoEntryRow')
@TableIndex(name: 'idx_undo_entries_step', columns: {#stepId})
class UndoEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get stepId => integer()();
  TextColumn get targetTable => text()();
  TextColumn get rowKey => text()();
  TextColumn get beforeJson => text().nullable()();
  TextColumn get afterJson => text().nullable()();
}
