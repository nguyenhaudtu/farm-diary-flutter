# Farm Diary – Nhật ký nông nghiệp (Bản giao cho Claude Code)

Cập nhật: 27/11/2026. Đặt tại gốc dự án (`fl/CLAUDE.md`).

## 0. Quy tắc làm việc bắt buộc
- **Ngôn ngữ:** Trả lời ngắn gọn, rõ ràng bằng tiếng Việt.
- **Quy trình:** Trình bày phương án thiết kế ngắn gọn trước, **chờ duyệt rồi mới code**. Làm từng bước, không tự gộp hay bỏ bước. Chỗ nào chưa rõ phải hỏi lại.
- **Tài liệu theo phân hệ (chỉ đọc file liên quan tới phần đang làm, không quét thừa):**
  - Giao diện, hiệu ứng, màn hình lớn/Tablet, Hôm nay, Thư viện: `docs/01-giao-dien-hieu-ung.md`
  - Ca làm, ngày tháng, chu kỳ, công thức pha, nhắc việc: `docs/02-ca-lam-ngay-thang.md`
  - Kho phân thuốc, vật tư, tồn kho bình quân, công làm: `docs/03-kho-vat-tu-cong.md`
  - Chi phí, trả công/nợ, thống kê, tổng kết mùa, CSV: `docs/04-chi-phi-thong-ke.md`
  - Cài đặt 3 tab, đồng bộ Google Sheets/Drive, thời tiết, OTA: `docs/05-cai-dat-dong-bo.md`
- **Kiểm thử:** Chạy `flutter analyze` và `flutter test` sau mỗi bước. Kiểm tra trên cả điện thoại (S24 Ultra, 360–412 px), Tablet (Tab S9, iPadOS) và Desktop (1280, 1920 px), cả **Sáng** và **Tối**.
- **Bảo mật:** Không tự nhập mật khẩu, token hay khóa API vào mã nguồn.

## 1. Mục đích & Hiện trạng
- **Mục đích:** Sổ nhật ký điện tử **offline-first** cho vườn sầu riêng Thái (Dona) ở Tây Nguyên, đồng bộ Google Sheets + Drive qua Apps Script (`Code12.gs`).
- **Lý do dùng Flutter:** Khắc phục giật lag khi vuốt trang/lịch và trễ khi bấm điều hướng nhanh trên WebView. Vẽ GPU 120 Hz, `PageView` giữ sống trang. Cài song song với app cũ (`vn.farmdiary.flutter`, tên *"Farm Diary (mới)"*).
- **Hiện trạng:** Flutter 3.50.1, Dart 3.14 (`package:material_ui/material_ui.dart`), SQLite qua **Drift** (17 bảng chuẩn + outbox + bảng Hoàn tác cục bộ). Đã xong Đợt 1 & Giai đoạn 2 (schema, chuỗi ca, tồn kho bình quân gia quyền, mốc 23h, Hoàn tác).

## 2. Cấu trúc 17 bảng dữ liệu (Khớp `Code12.gs`)
Mọi bảng đều có `id, updatedAt, syncedAt, deleted` (xóa mềm):
- `settings`: `value` (cấu hình đồng bộ; khóa `ui.*` chỉ lưu cục bộ trên từng máy)
- `plots`: `name, areaHa, treeCount, note`
- `seasons`: `name, startDate, endDate, note`
- `cycles`: `plotId, seasonId, bloomStartDate, pollinationDate, note`
- `items`: `kind, name, group, unit, price, composition, phiDays, minStock, note, images(j), lastInDate, usage, doseQty, doseUnit, waterL, methods(j)`
- `stock_moves`: `itemId, type(nhap|xuat|dieu_chinh), qty, unitCost, date, source, note`
- `shifts`: `date, startTime, endTime, stage, batchNo, workTypes(j), plotIds(j), weather, tempManual, cycleId, note, images(j), costSplit, title, remind(j), waterMin, recipeId, tplName, endDate, doing(b), mix(j), ser(j), som(b)`
- `shift_items`: `shiftId, itemId, qty, unitCostSnap, amount`
- `labor`: `shiftId, worker, kind, units, unitPrice, amount, note, task`
- `reminders`: `type, dueDate, fromShiftId, status(cho|xong), content, calendarEventId, edited(b)`
- `weather_daily`: `date, tmin, tmax, tmean, rain, source, isForecast(b)`
- `harvest_batches`: `seasonId, batchNo, date, cycleId, note`
- `harvest_grades`: `batchId, grade, kg, pricePerKg`
- `stage_guides`: `stage, anchor, fromDay, toDay, task, suggestion`
- `recipes`: `name, kind, stage, lines(j), waterL, method, note`
- `payments`: `worker, type, date, amount, note, periodFrom, periodTo`
- `expenses`: `date, category, name, amount, seasonId, note`

## 3. Quy ước chung toàn app
- **Icon:** Dùng icon SVG nét mảnh từ `lib/ico.dart`, **tuyệt đối không dùng emoji**.
- **Định dạng:** Ngày lưu `YYYY-MM-DD` (múi giờ +7), hiển thị `dd/mm/yyyy` hoặc `dd/mm`. Tiền có dấu phân cách nghìn; số lớn rút gọn (`400k`, `1.2tr`). Mỗi dòng dữ liệu nằm trên 1 hàng (`ellipsis`), không lặp số liệu.