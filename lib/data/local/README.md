# data/local — Drift (SQLite)

- `tables.dart`: toàn bộ schema — 17 bảng khớp `Code12.gs` + 4 bảng cục bộ.
  Khóa chính TEXT `id`, không dùng FK để Hoàn tác an toàn.
- `converters.dart`: lưu danh mục theo MÃ bản PWA (`bo_phan`, `phan_thuoc`,
  `nhap`/`xuat`/`dieu_chinh`…) và cột JSON (`j`).
- `app_database.dart`: `AppDatabase` (schemaVersion 2). Mở bằng `AppDatabase.open()`.
- Sinh mã sau khi sửa bảng:

```powershell
D:\src\flutter\bin\cache\dart-sdk\bin\dart.exe run build_runner build
```

Web cần thêm `sqlite3.wasm` và `drift_worker.js` vào thư mục `web/` trước khi chạy bản web với DB thật.

## 17 bảng đồng bộ (đều có `id, updatedAt, syncedAt, deleted`)

| Bảng | Trường (như Sheets) | Cột cục bộ thêm |
|---|---|---|
| `settings` | value | — (khóa `ui.*`/`sys.*` không đẩy lên) |
| `plots` | name, areaHa, treeCount, note | |
| `seasons` | name, startDate, endDate, note | |
| `cycles` | plotId, seasonId, bloomStartDate, pollinationDate, note | |
| `items` | kind, name, group, unit, price, composition, phiDays, minStock, note, images, lastInDate, usage, doseQty, doseUnit, waterL, methods | qtyOnHand, avgCost (đệm) |
| `stock_moves` | itemId, type, qty, unitCost, date, source, note | |
| `shifts` | date, startTime, endTime, stage, batchNo, workTypes, plotIds, weather, tempManual, cycleId, note, images, remindAfterDays, costSplit, title, remind, waterMin, recipeId, tplName, endDate, doing, mix, ser, som | status (tính sẵn, khớp doing/som/nhắc `rm_<id>_plan`) |
| `shift_items` | shiftId, itemId, qty, unitCostSnap, amount | |
| `labor` | shiftId, worker, kind, units, unitPrice, amount, note, task | paidBy |
| `reminders` | type, dueDate, fromShiftId, status, content, calendarEventId, edited | |
| `weather_daily` | date, tmin, tmax, tmean, rain, source, isForecast | |
| `harvest_batches` | seasonId, batchNo, date, cycleId, note | |
| `harvest_grades` | batchId, grade, kg, pricePerKg | |
| `stage_guides` | stage, anchor, fromDay, toDay, task, suggestion | |
| `recipes` | name, kind, stage, lines, waterL, method, note | |
| `payments` | worker, type, date, amount, note, periodFrom, periodTo | debt |
| `expenses` | date, category, name, amount, seasonId, note | |

Mọi bảng còn có `createdAt` cục bộ (thứ tự nhập liệu). Tên cột SQLite là
snake_case (`work_types`…); tầng đồng bộ dùng tên trường gốc.

## Bảng cục bộ

- `plot_tree_groups`: số cây theo năm trồng.
- `outbox`: hàng đợi đồng bộ (bảng + id, gộp trùng), ghi tự động khi lưu /
  Hoàn tác / Làm lại.
- `undo_steps`, `undo_entries`: Hoàn tác / Làm lại.

Ảnh nằm trong `shifts.images` / `items.images` như bản PWA
(`{id, shotDate, ts, fileId, thumbId}`); Thư viện gom từ hai cột này.
