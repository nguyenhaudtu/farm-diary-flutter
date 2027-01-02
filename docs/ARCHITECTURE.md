# Kiến trúc Farm Diary (Flutter)

Phân lớp một chiều: **ui → state → domain ← data**. Widget không chứa nghiệp vụ; mọi tính toán (tồn kho bình quân gia quyền, trạng thái ca, mốc 23h, công/chi phí) nằm ở `domain/services` và được gọi qua controller ở `state/`.

```
lib/
├── main.dart                 # Khởi tạo: prefs, locale vi, ProviderScope
├── app.dart                  # MaterialApp: theme Sáng/Tối/Hệ thống, localization
├── core/                     # Dùng chung, không phụ thuộc nghiệp vụ
│   ├── theme/                # Bảng màu, ThemeData, AppColors (ThemeExtension)
│   ├── format/               # Định dạng tiền/số/ngày chuẩn VN, ô nhập tiền
│   └── layout/               # Breakpoint: isWide (>=720 × >=521)
├── domain/
│   ├── models/               # Model thuần Dart, bất biến (Shift, StockItem…)
│   └── services/             # Nghiệp vụ thuần (Giai đoạn 2+: StockService, ShiftService)
├── data/
│   ├── local/                # Drift (SQLite) – bảng, DAO, migration (Giai đoạn 2)
│   ├── remote/               # Apps Script / Open-Meteo – đồng bộ nền (Giai đoạn sau)
│   ├── repositories/         # Kho, Ca làm, DbWrites, Cài đặt, FarmQueries (stream cho UI)
│   └── demo/                 # Nạp dữ liệu mẫu (ghi qua repository)
├── state/                    # Riverpod Notifier/Provider
│   ├── settings/             # Cài đặt app (theme, màu, vuốt chuyển trang)
│   ├── navigation/           # Tab hiện tại, PageController dùng chung
│   └── data_providers.dart   # Provider đọc repo
└── ui/
    ├── shell/                # App Shell: header, thanh pill, cột trái, nút +
    ├── pages/                # 6 tab + Cài đặt/Lịch sử/Công thức/Cẩm nang
    └── widgets/              # Widget dùng chung (viên thuốc, thẻ…)
```

## Nguyên tắc điều hướng & hiệu năng
- 6 tab (Hôm nay · Nhật ký · Kho · Thống kê · Thư viện · Tiền) nằm trong **một `PageView` duy nhất** (GlobalKey để giữ nguyên khi đổi bố cục điện thoại ↔ màn rộng). Mỗi trang dùng `AutomaticKeepAliveClientMixin` + `RepaintBoundary` → giữ trạng thái cuộn/tab con, không dựng lại khi quay lại.
- Viên nền (pill) trên thanh điều hướng đọc trực tiếp `PageController.page` qua `AnimatedBuilder` → chỉ thanh điều hướng vẽ lại theo khung hình, trang không bị rebuild trong lúc vuốt.
- Bấm tab kề: trượt 260 ms; bấm tab xa: `jumpToPage` (không dựng các trang trung gian). Bấm liên tục: animation mới ghi đè animation cũ, chỉ số tab lấy từ `onPageChanged` nên không chồng chéo.
- Trượt ngón tay dọc thanh điều hướng: chỉ di chuyển pill, nhấc tay mới chuyển trang (giống bản PWA 286).
- Tab con (Tuần/Tháng/Ca làm, Phân thuốc/Vật tư, Việc/Tổng chi/Tổng kết, Công/Chi phí) chuyển bằng chạm + hiệu ứng trượt theo hướng, không lồng `TabBarView` để tránh tranh chấp cử chỉ với `PageView` ngoài.
- **Thanh tab điện thoại Trên/Dưới**: Cài đặt › Điều hướng, lưu `ui.tabBarPos`.
- **Ghi nhớ trạng thái xem** (`state/settings/view_memory.dart`, chỉ SharedPreferences): tab (`ui.view.tab`), tab con Nhật ký/Kho/Tiền (`ui.view.diary`, `ui.view.stock.kind`, `ui.view.money`) qua mixin `RememberedSubTab`.
- **Ẩn thanh khi cuộn** (điện thoại, công tắc `ui.autoHideBars`): cuộn xuống > 24 px ẩn thanh công cụ + thanh tab (co chiều cao, vùng trang giãn ra); cuộn lên, về đỉnh, kéo nhẹ ở đỉnh hoặc đổi tab thì hiện lại. Trang quá ngắn không ẩn. Màn rộng không ẩn.
- **Vuốt ô ca** (`ShiftTile`, quy ước bản cũ): vuốt trái = Nhân bản sang hôm nay; vuốt phải = Xong (ca Chưa làm/Đang làm) hoặc Chưa làm (ca đã xong). Ca tương lai chỉ vuốt trái. Ô bật lại chỗ cũ, có thông báo (tự tắt sau 4 giây).
- **Nút Back** (`state/navigation/back_handlers.dart`): bảng/hộp thoại → thoát chỉnh ô → lớp phủ của trang (ô tìm kiếm…, mức `overlay`) → khung chi tiết → về tab con đầu (mức `subTab`) → về Hôm nay → "Bấm Back lần nữa để thoát" (trong 2 giây). Esc trên bàn phím chạy 3 mức đầu + đóng khung chi tiết.

## Khung màn rộng / tablet (>= 720×521)
- **Cụm điều hướng dọc** (`ui/shell/side_rail.dart`), từ trên xuống: Thanh công cụ (nút tròn) → 6 tab (viên nền trượt) → nút Thêm. Gọn 88 px (720–1099 px) / đầy đủ 220 px (>= 1100 px). Cửa sổ thấp < 620 px: tự thu nhỏ nút/tab để không phải cuộn.
- **Trái ↔ Phải**: nút mũi tên hai chiều trên cụm hoặc Cài đặt › Cụm điều hướng. Lưu `ui.navSide` (SharedPreferences để mở app không nháy + bảng `settings`; khóa `ui.*` chỉ trên máy, không đẩy Sheets). Menu nút + tự bật về phía còn trống.
- **Master–Detail** (`ui/details/`): vùng trang (trừ cụm điều hướng) >= 1000 px → danh sách trái + khung chi tiết phải (38% vùng trang, 400–520 px). Nhật ký/Kho/Tiền/Thư viện luôn giữ chỗ khung (mở/đóng không làm danh sách co giãn); Hôm nay chỉ mở khung khi bấm ca. Mỗi tab nhớ mục đang mở (`openDetailsProvider`, chỉ trong phiên). Esc / nút Back đóng khung. Hẹp hơn: cùng nội dung mở thành bảng trượt lên. Chi tiết: ca (`ShiftDetail`: tiền, vật tư, công, đổi trạng thái), mặt hàng (tồn, giá BQ, lịch sử phiếu), người làm (Công – Trả – Còn, ngày công), ảnh. Cài đặt >= 1000 px: danh mục trái, nội dung phải.
- **Lưới ô chỉnh được** (`ui/widgets/dash_grid.dart`, xếp lưới thuần ở `domain/services/grid_pack.dart`): Hôm nay, Nhật ký › Thống kê, Kho (ô tổng hợp trên danh sách), Tiền › Thống kê. 2 cột (< 600 px) / 4 cột (< 1000 px) / 6 cột; hàng cao 112 px. Nhấn giữ ô → chế độ chỉnh: giữ-kéo đổi chỗ, nút cỡ (1×1, 2×1, 1×2, 2×2, cả hàng) hoặc kéo tay nắm góc, ẩn/hiện, Mặc định, Xong (Esc/Back/đổi tab cũng thoát). Khi chỉnh, vuốt ngang chuyển trang tạm tắt. Ngoài chế độ chỉnh, ô tự giãn lấp chỗ trống → lưới kín, bằng đáy. Lưu `ui.layout.<trang>` (SharedPreferences + bảng `settings`, chỉ trên máy).
- **Kho** (`ui/pages/inventory/inventory_page.dart`, trạng thái xem `state/inventory/stock_view.dart`): Phân thuốc | Vật tư; dòng "Kho … · n mặt hàng · Tồn kho …"; lọc Tất cả/Còn/Sắp hết/Đã hết (kèm số); dạng **thẻ** (thẻ theo nhóm A→Z, "Khác" cuối; xếp nhiều cột theo bề rộng 1–4 cột, thẻ cuối mỗi cột giãn → bằng đáy; mỗi mặt hàng: chấm trạng thái + tên, "tồn đơn vị · ngày nhập cuối") hoặc **bảng** (bấm tiêu đề cột để xếp/đảo chiều; < 560 px chỉ Tên/Tồn/Giá trị). Xếp theo: Nhập gần nhất (mặc định), Tên, Tồn, Giá BQ, Giá trị, Trạng thái. Tìm kiếm (nút kính lúp nổi) theo tên/nhóm/đơn vị, không phân biệt dấu (`core/format/vn_text.dart`); Back/Esc đóng ô tìm. Ô tổng hợp mặc định ẩn, bật trong menu Xem. Lưu `ui.view.stock.mode/sort/desc/filter/tiles` (chỉ trên máy). Màu chấm: Còn xanh, Sắp hết đỏ, Đã hết xám (dùng chung cả app).
- **Chi tiết mặt hàng** (`ui/details/stock_item_detail.dart`): nút Nhập / Xuất / Kiểm kê; menu ⋮ Nhập, Xuất, Kiểm kê, Sửa, Gộp vào…, Xóa (`ui/forms/stock_actions.dart`); thông tin (thành phần, công dụng, liều/nước, PHI, ghi chú); ảnh; lịch sử phiếu (chạm phiếu bấm tay → xóa phiếu). Mỗi thao tác một giao dịch, có thông báo; Xóa hỏi xác nhận. Gộp xong mở luôn mặt hàng đích tại cùng khung (bảng trượt lên trên điện thoại cũng chuyển được mục). Xóa bị chặn nếu mặt hàng đang có trong ca (`ItemInUseException` → gợi ý gộp/sửa ca); xóa = xóa mềm mặt hàng + phiếu tay.
- **Form** (`ui/forms/`): màn rộng mở hộp thoại 560 px, điện thoại mở bảng trượt lên (tự đẩy khi bàn phím mở). Thêm/Sửa mặt hàng (`item_form.dart`): gợi ý nhóm/đơn vị đã dùng; **gợi ý tên trùng** (`VnText.similar`: bỏ dấu/khoảng trắng, chứa nhau ≥ 4 ký tự, sai 1–2 ký tự) → Mở mặt hàng có sẵn hoặc (khi sửa, cùng loại) Gộp. Nút + › Phân thuốc / Vật tư mở form Thêm, lưu xong sang Kho và mở chi tiết. Số lượng gõ "1,5" hoặc "1.5"; tiền có dấu chấm nghìn.
- **Ảnh mặt hàng** (`ui/details/item_images.dart`): Chụp ảnh / Chọn nhiều ảnh (`image_picker`; web: chọn file) → nén ở luồng nền (`domain/services/image_compress.dart`, gói `image`: cạnh dài ≤ 1280 px JPEG 0.78, > 400 KB → 0.65; ảnh nhỏ 320 px 0.7) → gắn nhãn (Bao bì, Nhãn sau, Thành phần, Hóa đơn, Khác; gợi ý theo thứ tự chụp) + tên file tự đặt `ten-mat-hang_nhan_ddmmyyyy_n.jpg` (sửa được). Dữ liệu ảnh ở bảng cục bộ `image_blobs` (CSDL v3, chạy cả web); bản ghi `{id, name, tag, shotDate, local}` trong `items.images` (giữ khóa lạ của bản PWA/Drive). Xem ảnh lớn: phóng to, đổi nhãn/tên, xóa (hỏi xác nhận). Đẩy ảnh lên Drive: SyncEngine.uploadPendingImages (Lượt 3 – kết nối & hệ thống). Nhãn ảnh tự thêm: ImageTag là lớp (5 nhãn có sẵn + nhãn tự thêm lưu ở khóa pp.imageTags).
- **Công thức pha** (`ui/pages/misc/recipes_page.dart`, mở từ biểu tượng bình thí nghiệm trên thanh công cụ hoặc nút + › Công thức): danh sách theo loại (Pha thuốc phun / Pha phân / Chế phẩm sinh học / Khác), tìm không dấu theo tên công thức hoặc phân thuốc; >= 900 px chia đôi danh sách | chi tiết, hẹp hơn mở trang chi tiết. Chi tiết: các bước pha theo thứ tự, liều + tồn còn, nước (lít), giá vốn ước tính (theo giá BQ), cách pha, ghi chú; Sửa / Nhân bản / Xóa. Dữ liệu `recipes.lines = [{itemId, qty}]` theo **thứ tự pha** (`data/repositories/recipe_repository.dart`); Gộp mặt hàng tự đổi dòng công thức. Form (`ui/forms/recipe_form.dart`): loại, giai đoạn, danh sách có **tay nắm kéo thả đổi thứ tự** (`ReorderableListView`), liều từng dòng, chọn từ kho, nước, cách pha; chặn trùng tên. **Gợi ý lưu**: `domain/services/recipe_suggest.dart` gom các ca có cùng TẬP mặt hàng (không phân biệt thứ tự), >= 2 ca và chưa có công thức cùng tập → thẻ "Gợi ý từ lịch sử ca" (bấm Lưu mở form điền sẵn theo ca mới nhất; loại suy từ loại việc: phun lá/thân cành/xử lý bệnh → phun, bỏ phân/tưới phân → phân). Chi tiết ca có nút "Lưu thành công thức".
- **Web**: `web/sqlite3.wasm` (sqlite3 3.9.2) và `web/drift_worker.js` (drift 2.35.4) lấy từ trang phát hành chính thức; nâng phiên bản drift/sqlite3 thì thay 2 file này cho khớp.

## Nghiệp vụ cốt lõi (Giai đoạn 2)
- `domain/services/stock_ledger.dart`: tồn & giá vốn **bình quân gia quyền di động**, tính lại từ toàn bộ phiếu theo ngày (nhập → xuất → kiểm kê trong cùng ngày), nên phiếu ghi lùi ngày vẫn đúng. `stock_items` chỉ là bộ nhớ đệm.
- `domain/services/shift_rules.dart`: trạng thái ca, ca tương lai luôn Chưa làm, ca mới sau 21h → ngày mai, chốt 23h. **Mỗi ca = 1 ngày**; ca dài ngày là chuỗi n ca (`ser = {id, i, n, useLeft, more}`). Kết thúc sớm → bỏ các ca Chưa làm phía sau; "Chưa làm hôm nay" → dời ca này và các ca Chưa làm phía sau 1 ngày. Trả về danh sách `ShiftOp` thuần, repository áp xuống DB.
- Chốt 23h (khi mở app, khi quay lại app, hẹn giờ 23:00 trong app): Đang làm → Đã làm; Chưa làm quá hạn → dời sang ngày sau, kéo theo các ca Chưa làm phía sau trong chuỗi; ca tương lai lỡ Đang làm → Chưa làm + hoàn kho (chạy mỗi lần mở app). Khi app tắt: tác vụ nền workmanager chạy lại chốt sổ sau 23h (xem Lượt 3 – kết nối & hệ thống; chưa thử trên máy thật).
- Trạng thái lưu như bản PWA: nhắc `rm_<id>_plan` (`ke_hoach`, `cho`) + `doing` + `som`; cột `status` cục bộ luôn khớp.
- Trừ kho: khi ca ≠ Chưa làm, trừ ca thứ 2+ "dùng phần còn lại" mà không "pha thêm". Mỗi dòng `shift_items` ↔ một phiếu `sm_<id dòng>` (xuat, source = id ca, giá = unitCostSnap, ngày ca). Hoàn kho = xóa mềm phiếu (giữ mã, khôi phục khi trừ lại). Sửa ca giữ mã dòng và giá chụp của mặt hàng cũ. Thiếu kho thì báo và hủy cả giao dịch. "Dự kiến dùng" = tổng số lượng trong các ca Chưa làm.
- `data/repositories/db_writes.dart` (2.22.0, thay Hoàn tác): `DbWrites.run((w) async {...})` = một giao dịch; `DbWriter.upsert / patch / delete` tự đặt `updatedAt = bây giờ`, `syncedAt = null` và đưa hàng của bảng đồng bộ vào `outbox`. Gọi lồng nhau dùng chung một giao dịch (Zone).
- **Xóa mềm**: `DbWriter.delete` chỉ đặt `deleted = 1`. Mọi truy vấn bỏ qua hàng `deleted`.

## Offline-first (từ Giai đoạn 2)
- Drift là nguồn dữ liệu duy nhất cho UI (stream query → Riverpod `StreamProvider`).
- Đồng bộ Apps Script chạy nền qua hàng đợi `sync_outbox`, không chặn UI.
- Mọi thao tác ghi đi qua repository → `DbWrites.run` (giao dịch + outbox).

## Ca làm & Nhật ký đầy đủ (Giai đoạn 3 – Lượt 1)
- `domain/services/shift_form_rules.dart` (thuần): `StageSuggest` (giai đoạn theo tháng N của vụ / tuổi trái ≥ 120 ngày), `WorkMaterials` (lọc nhóm phân thuốc theo loại việc), `RecipeMix` (phối nhiều công thức × số lần pha, gộp vật tư trùng, tính lại từ nguồn).
- `ShiftRepository`: `inputOf`/`ShiftInput.asCopy` (nạp form Sửa / Nhân bản), `saveTemplate`/`watchTemplates` (ca mẫu `tplName`), `workerRates` (người làm + giá/kiểu công gần nhất theo ngày ca), `suggestStage`.
- `ui/forms/shift_form.dart` + `shift_actions.dart`: form Thêm/Sửa ca (lô → ngày → giai đoạn gợi ý → loại việc → tên ca tự đặt → công thức/phân thuốc → công → ghi chú → ca dài ngày / ca mẫu); Nhân bản từ ca gần đây / ca mẫu; hỏi áp dụng cho các ca Chưa làm phía sau khi sửa ca trong chuỗi.
- `ui/details/shift_detail.dart`: dải ghi chú vàng, 4 nút trạng thái, lưới Công thức / Nhân bản / Lưu mẫu / Sửa / Xóa.
- `ui/pages/diary/diary_page.dart`: Tuần (7 thẻ ngày, đổi chiều T2→CN / CN→T2), Tháng 6 hàng (màn rộng hiện tên ca), Ca làm (`PeriodBar(shifts: true)` Tuần/Tháng/Vụ + 3 ô trạng thái trong thanh lọc, mặc định tắt Đã làm). Bấm lại Tuần / Tháng (`PillSegmented.onReselect`) chọn ngày đầu. Thống kê việc (`WorkStatsView`: thẻ Thời gian tưới, bấm loại việc mở danh sách ca) nằm ở `ui/pages/stats/stats_page.dart` › Việc. Lọc trạng thái + `shiftsInSpan` ở `state/diary_range.dart`; kỳ ở `state/money_period.dart` (`shiftPeriodProvider`, `shiftSpanProvider`).
- `ui/shell/day_reminder.dart`: từ 22:00 mở bảng "Cập nhật ca hôm nay" (Đã làm / Đang làm / Chưa làm hôm nay), mỗi ngày một lần, nhớ ở `ui.dayRemind.shown`. Thông báo hệ thống khi tắt app: DayReminderScheduler + workmanager (Lượt 3 – kết nối & hệ thống).
- Chưa làm trong Lượt 1: ảnh trong form ca (chụp/chọn nhiều, nhãn), "Nhắc lại việc" 7–10–14 ngày.

## Màn hình lớn – Lượt 2
- Đã đối chiếu docs/01: cụm dọc, đổi Trái↔Phải, Master–Detail (Esc), lưới nhấn giữ chỉnh ô (`ui.layout.*`) đã đúng.
- Bổ sung: vuốt ngang khối lịch Tuần/Tháng chỉ chuyển tuần/tháng (không đổi tab); ẩn thanh khi cuộn xuống > 8 px, hiện lại khi cuộn lên ≥ 70 px.
- Chưa làm: form Thêm/Sửa ca trong khung Detail (hiện là hộp thoại ở màn rộng).

## Tiền & Thống kê, Hôm nay, Thư viện ảnh (Giai đoạn 3 – Lượt 3)

**Dữ liệu & logic (thuần, có test)**
- `data/repositories/money_repository.dart`: trả công (`pay` tích ngày công → `labor.paidBy = id phiếu`, kèm "trả nợ riêng" `payments.debt`), `updatePayment`, `deletePayment` (công tự mở lại), chi phí khác (`addExpense/updateExpense/deleteExpense`), thu hoạch (`addHarvest` tự đánh số đợt, `updateHarvest`, `deleteHarvest`). Mọi ghi qua `undo.record`, xóa mềm.
- `data/repositories/farm_queries.dart`: `watchLabor` (bỏ công của ca Chưa làm; có đầu việc, số công, `paidBy`), `watchPayments`, `watchCostFacts` (chi phân thuốc / vật tư / công từ ca Đã làm + Đang làm), `watchHarvest`; `watchPhotos` có nguồn (Phân thuốc / Vật tư / Ca làm), nhãn, tên tệp.
- `domain/services/money_rules.dart`: `MoneyPeriod` (Tuần 7 ngày / Tháng 28–31 ngày từ ngày đầu tùy chọn, Vụ theo vị trí; `monthEnd`, `addMonths`, `previous`), `LaborLedger` (Công – Trả trong kỳ; **Còn = tổng công − tổng đã trả mọi thời gian**), `ExpenseSummary`, `CostStats` (chi phí gộp, 12 tháng, bình quân/cây, so cùng kỳ), `SeasonSummary` (hạng A/B/C/Dạt/Kem, doanh thu, lợi nhuận).
- Xuất dữ liệu: `data/system/report_service.dart` gom dữ liệu một mục thành `ReportDoc` (`domain/models/report_doc.dart`), `options()` trả danh sách ca / mặt hàng để tick; `domain/services/report_pdf.dart` dàn trang bằng gói `pdf`, phông Roboto ở `assets/fonts/` (2.35.0); `domain/services/export_period.dart` là kỳ xuất. Test đọc lại chữ trong PDF bằng `test/helpers/pdf_text.dart`. Test override `exportShareProvider`, `exportSaveProvider`. Web: `exportTwoStepProvider`, `exportShareOnlyProvider`; `core/platform/ios_web.dart` (`iosWeb`) tắt mọi kiểu tải xuống trên iPhone. `web/index.html` giữ một Web Lock làm dấu: quay lại trang mà mất khóa (kết nối drift cũng đã đóng) thì tải lại trang. Đọc stream bằng `_once`, không dùng `stream.first` (treo khi giao diện đang nghe cùng truy vấn).
- `domain/services/lunar.dart` (âm lịch VN múi giờ +7, Can Chi, 24 tiết khí), `sun_times.dart` (bình minh / nắng đỉnh / hoàng hôn offline, công thức NOAA), `today_rules.dart` (lời chào, ca dự kiến 3 tên không trùng, cách ly thuốc PHI, lịch tưới theo giai đoạn + mưa, chu kỳ ra hoa & tuổi trái +105…120 ngày), `photo_rules.dart` (lọc nguồn/nhãn, gom Ngày/Tuần/Tháng).

**Giao diện**
- Trang Tiền: `ui/pages/money/` — `period_bar.dart` (kỳ dùng chung 3 tab), `money_page.dart` (Công: Theo tên / Theo việc; Chi phí: Theo loại / Theo ngày), `money_stats.dart` (Tổng chi: DashGrid + biểu đồ Cột/Tròn `fl_chart`; `SeasonHarvestSection` dùng trong Tổng kết). Form: `ui/forms/money_forms.dart` (chi phí, trả công, đợt thu hoạch), `export_dialog.dart`. Nút "+" nhanh: Chi phí / Trả công mở form thật.
- Hôm nay: 11 ô chỉnh được (`greeting, lunar, week, sun, upcoming, phi, water, cycle, weather, stock, quick`). Ô "Tuần này": Ca làm → Thống kê › Việc (khoảng Tuần); Tiền chi → Thống kê › Tổng chi (kỳ Tuần) qua `state/navigation/sub_tab_request.dart` (+ ghi nhớ `ui.view.*` cho trang chưa dựng).
- Thư viện: lọc Tất cả / Phân thuốc / Vật tư / Ca làm + nhãn, Ngày/Tuần/Tháng, mới/cũ; lưới ≥ 3 cột có dải tên; `photo_viewer.dart` (toàn màn hình, lướt, phóng to, tải trước ảnh kề, tải về qua `photoSinkProvider`); "Bộ nhớ ảnh" (dung lượng, xóa ảnh gốc đã lên Drive — `ImageRepository.stats/clearUploadedFull`).

**Khóa cài đặt dùng (chưa có giao diện nhập, để Lượt Cài đặt):** `garden.lat`, `garden.lng`, `garden.place` (vị trí vườn; mặc định Tây Nguyên), `garden.waterDays.<mã giai đoạn>`, `garden.waterMin.<mã giai đoạn>`, `garden.waterStage`, `garden.waterRemind` (nhắc tưới; `waterSettingsProvider`, `waterAdviceProvider`, `waterReminderProvider` ở `state/today_data.dart`).

**Chưa làm / ghi chú:** thời tiết đọc từ bảng `weather_daily` (chưa có nguồn tải Open-Meteo, hiện "Chưa có dữ liệu"); UV và giờ mưa + % xác suất cần dữ liệu theo giờ nên chưa hiện; xóa ảnh gốc trên Drive chỉ hoạt động sau khi có đồng bộ Drive (`uploadedAt`).

## Kết nối & hệ thống (Giai đoạn 3 – Lượt 3b)

**Đồng bộ Google Apps Script / Drive** (`data/sync/`, `state/sync_state.dart`)
- `sync_transport.dart`: `POST` JSON `text/plain` `{key, action, ...}`; **tự xử lý 301/302/303/307/308** bằng `GET` theo `location` (tối đa 5 lần); `ok=false` / không phải JSON / mã HTTP lỗi → `SyncException` (mất mạng có cờ `offline`, im lặng thử lại).
- `sync_codec.dart`: hàng SQLite ⇄ bản ghi Sheets bằng metadata cột của Drift (tên trường camelCase đúng `Code12.gs`). `updatedAt` = mili-giây, các ngày khác `YYYY-MM-DD`, cột `j` gửi dạng chuỗi JSON. **Cột chỉ cục bộ không gửi và không bị ghi đè khi tải về** (`createdAt, syncedAt, items.qtyOnHand/avgCost, shifts.status, labor.paidBy, payments.debt`); `images` bỏ khóa `local` khi gửi và **giữ `local` của máy** theo id ảnh khi tải về (`keepLoc`). Ghi bản server chỉ khi `updatedAt` server ≥ máy. Ngày lưu trong SQLite theo định dạng Drift (`ISO + " +07:00"`, xem `SyncCodec.iso`).
- `sync_engine.dart` — `sync()` 4 bước: (1) đẩy `outbox` theo lô ≤ **200**, bản `stale` server trả về ghi đè ngược (`force`), chỉ xóa đúng dòng outbox đã đọc (hàng sửa lại giữa chừng có `seq` mới nên không mất); (2) `pull {since: cursor}` nhiều trang theo `more`; (3) lưu `cursor` ở khóa `sys.sync.cursor`; (4) hàng đợi ảnh `imgq` = `image_blobs` chưa có `uploadedAt`: `uploadImage` → ghi `fileId`/`thumbId` vào `images` của mặt hàng / ca (và đẩy lại bản ghi đó). Sau khi tải: tính lại `shifts.status` (som → Kết thúc sớm; doing → Đang làm; còn nhắc `rm_<id>_plan` chờ → Chưa làm; còn lại Đã làm) và tồn / giá BQ từ `stock_moves`. `downloadMissingImages` (song song 3 ảnh, dừng được, lọc theo ngày chụp / vụ) tải ảnh còn thiếu theo `fileId` bằng `getImage`.
- `SyncService` (Riverpod): chạy khi mở app, khi `resumed`, sau khi lưu (debounce 4 giây theo `outbox`) và mỗi 5 phút; gộp lần chạy trùng. **URL Web App và mã khóa do chủ vườn tự nhập** ở Cài đặt → Kết nối, lưu ở khóa cục bộ `sys.sync.url` / `sys.sync.key` (không vào mã nguồn, không đẩy lên Sheets, không có trong file sao lưu). Chế độ ảnh `app.imageMode` (`local` mặc định: sau mỗi lần đồng bộ tự tải tối đa 20 ảnh còn thiếu; `online`: không tải).
- **Giao thức đã đối chiếu với `Code12.gs` v1.12.0**: mọi phản hồi bọc `{ok:true, data:{…}}` (`SyncTransport` chỉ giữ `data`); `push {ops}` (≤ 500 thao tác) → `{applied, skipped, stale:[{table, record}], rejected}`; `pull {since}` → `{tables:{bảng:[bản ghi]}, cursor}` (lọc theo `syncedAt` của server, không phân trang); `uploadImage {name, mime, shotDate, dataBase64, thumbBase64}` → `{fileId, thumbId, size}` (≤ 3 MB); `getImage {fileId}` → `{mime, dataBase64}` (ảnh nhỏ tải bằng `thumbId`). **Cột kiểu `j` gửi / nhận dạng JSON thật** (server tự stringify; rỗng trả `[]` nên `ser`/`mix` rỗng → null, `remind` rỗng → `{}`). Giá trị `settings.value` do Sheets / bản PWA ghi có thể là chuỗi thô (không phải JSON) nên `SettingsRepository` đọc chịu lỗi. Server tự lấy thời tiết (`source = 'auto'`; `'tay'` không bị ghi đè) và dùng khóa `lat` / `lon`: app dùng làm tọa độ dự phòng khi chưa có `garden.lat/lng`.

**Thời tiết** (`data/weather/weather_service.dart`, `state/weather_state.dart`)
- Open-Meteo theo `garden.lat/lng` (**chỉ tự tải khi vườn đã khai báo tọa độ**): nhiệt độ hiện tại, 7 ngày, UV, xác suất mưa, giờ mọc / lặn, khung giờ mưa (gộp các giờ liên tiếp có mưa ≥ 0,1 mm). Cache `sys.weather.cache` **40 phút**, lỗi mạng dùng lại cache; ghi `weather_daily` (hôm qua → +7 ngày, chỉ đẩy lên Sheets khi số liệu đổi). Thẻ "Mặt trời & mưa" ở Hôm nay hiện khung giờ mưa, xác suất, UV.
- Âm lịch / Can Chi / tiết khí: tính cục bộ từ Lượt 3 (`domain/services/lunar.dart`).

**Nhắc ca & chốt sổ khi app tắt** (Android)
- Cài đặt → Ứng dụng → Nhắc ca làm: bật / tắt, giờ (mặc định 22:00; khóa `ui.dayRemind.on/at`), "Xem ca hôm nay", "Gửi thử thông báo".
- `NotificationPort` (`flutter_local_notifications`, múi giờ Asia/Ho_Chi_Minh): hẹn **một** thông báo cho lần nhắc kế tiếp (`DayReminder.scheduleTarget`: nếu hôm nay đã hết ca chờ thì dời sang mai), chế độ `inexactAllowWhileIdle` (có thể lệch vài phút, không cần quyền báo thức chính xác). `DayReminderScheduler` hẹn lại khi mở app, khi `resumed`, đổi giờ / bật tắt, đổi số ca chờ.
- `background_tasks.dart` — `workmanager` đăng ký tác vụ định kỳ 24 giờ, lần đầu 23:05: `runDailyCloseJob` mở CSDL ở isolate nền, chạy `runDailyRollover` + `repairStock`, rồi hẹn lại thông báo kế tiếp (nên nhắc vẫn tiếp tục khi người dùng không mở app).
- Android: `INTERNET`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, `REQUEST_INSTALL_PACKAGES`; receiver của `flutter_local_notifications`; desugaring + `compileSdk >= 37` (`android/app/build.gradle.kts`).

**Cài đặt 3 tab** (`ui/pages/settings/`, `state/settings/settings_layout.dart`)
- Tab **Ứng dụng** (Giao diện — 19 màu + màu tùy chỉnh + Blur; Điều hướng & cử chỉ; Nhắc ca; Định dạng; Dữ liệu mẫu), **Kết nối** (Google Sheets; Thời tiết; Hình ảnh & bộ nhớ đệm — nhãn ảnh, `Lưu về máy / Xem online`, tải ảnh Drive (tất cả / 30 / 15 ngày / theo vụ), bộ nhớ ảnh; Sao lưu & phục hồi; Cập nhật ứng dụng), **Vườn** (Lô; Vị trí; Số cây theo tuổi; Chu kỳ ra hoa; Nhắc tưới; Vụ mùa; Xuất dữ liệu).
- Điện thoại: thẻ thu gọn bấm mới xổ (nhớ trạng thái mở trong phiên). Vùng nội dung ≥ 900 px: Master–Detail. Ô tìm **không dấu** (mọi từ phải khớp tên / từ khóa / tên tab) lọc xuyên 3 tab và tự mở mục khớp. Nút "Tùy chỉnh mục": bật / tắt hiển thị và kéo đổi thứ tự theo từng tab, lưu ở `ui.settings.layout` (cục bộ từng máy).
- `GardenRepository`: lô, nhóm cây theo năm trồng (`plot_tree_groups`, cục bộ), chu kỳ ra hoa, vụ — đều qua `undo.record`, xóa mềm, vào `outbox`; vị trí `garden.lat/lng/place`, nhắc tưới `garden.waterDays.<mã giai đoạn>`, tuổi cây kinh doanh `garden.matureAge` (mặc định 3). `TreeRules` chia cây kinh doanh / cây tơ; `totalTreesProvider` (mẫu số chi phí bình quân / cây) nay là **số cây kinh doanh**.
- Sao lưu (`BackupService`): xuất / nhập JSON toàn bộ 17 bảng đồng bộ + `plot_tree_groups` + `image_blobs` (tùy chọn kèm ảnh, base64), giữ nguyên giá trị cột nên khôi phục chính xác cả cột cục bộ; **không chứa `sys.sync.*`**; nhập là một giao dịch (lỗi thì giữ dữ liệu cũ), xếp mọi bản ghi vào `outbox` để đồng bộ lại.
- **OTA Android** (`ota_service.dart`, `state/update_state.dart`, `ui/shell/update_dialog.dart`): 3 giây sau khi mở app hỏi `MultiUpdateSource` = `GitHubReleaseChecker` (release mới nhất, file `farmdiary-<build>.apk`) + `DriveUpdateChecker` (khi có Apps Script), lấy bản build cao nhất (`UpdateChecker` đọc `version.json` cũ vẫn giữ); `build` cao hơn bản đang cài (`package_info_plus`) → hộp thoại ghi chú thay đổi → tải APK có tiến trình (`ota_update`, có nút Hủy) → trình cài đặt Android cài đè, giữ dữ liệu.

**Chưa làm / chưa kiểm chứng thực tế**
- Chưa thử trên máy thật: thông báo hẹn giờ, `workmanager` lúc 23:05, OTA, đồng bộ với Apps Script / Drive thật (chỉ có test với máy chủ giả), Open-Meteo thật.
- Nhãn ảnh tự thêm đã dùng được ở chọn nhãn khi thêm / sửa ảnh mặt hàng; ảnh trong form ca vẫn chưa có (từ Lượt 1).
- Chế độ `Xem online` chỉ tắt việc tự tải; chưa có xem ảnh trực tiếp từ Drive theo yêu cầu.
- Còn lại từ trước: "Nhắc lại việc" 7–10–14 ngày, form ca trong khung Detail.

## Chỉnh sửa theo phản hồi (bản 2.1.0, build 3)
- **Đồng bộ**: sửa lỗi không đồng bộ được do phản hồi bọc trong `data` và cột `j` gửi sai dạng (xem mục giao thức ở trên).
- **Thanh chức năng** = thanh Tuần / Tháng / Ca làm / Thống kê (Nhật ký), Phân thuốc / Vật tư (Kho), Công / Chi phí / Thống kê (Tiền). Cài đặt "Thanh chức năng" (Dưới / Trên) đặt vị trí thanh này (`FunctionBarLayout`, màn rộng luôn ở trên). **Thanh điều hướng 5 tab luôn nằm dưới và luôn hiện.** "Ẩn thanh lọc khi cuộn xuống" thu gọn thanh lọc nằm dưới thanh chức năng (`AutoHideBar`: kỳ ngày tháng ở Tiền, bộ lọc Thư viện; ở Nhật ký / Kho thanh lọc nằm trong danh sách nên tự cuộn đi).
- **Thanh điều hướng**: ngón tay trượt tới tab nào, trang chuyển sang tab đó ngay (`NavController.dragUpdate`).
- **Form Thêm ca làm**: Tên ca ngay dưới tiêu đề; Giai đoạn là danh sách chọn; Loại công việc là lưới 3 cột chữ nhỏ; Thông tin thêm có Thời tiết (Có mây / Nhiều mây, Âm u, Mưa, Giông bão, Có gió, Sương mù; trống = tự theo Open-Meteo, mưa từ 1 mm/ngày). Mưa / Giông bão hiện nhãn cạnh tên ca (form, ô ca, chi tiết ca).
- **Loại công việc tự chỉnh** (Cài đặt → Ứng dụng → Loại công việc, khóa `app.workTypes`): thêm loại mới (mã `x_<tên không dấu>` lưu chung `shifts.workTypes`), đổi tên, ẩn / hiện, xóa loại tự thêm. `WorkTypeRegistry` giữ nhãn dùng chung; ca cũ giữ nguyên mã.

## Chỉnh sửa theo phản hồi (bản 2.1.1, build 4)
- **Chi tiết ca** (`ui/details/shift_detail.dart`): đổi trạng thái / kiểu dùng phân thuốc / số lượng chỉ là **bản nháp**; nút tròn **Lưu** (ghi trong một giao dịch, ở lại trang), **Đóng** (thoát, bỏ nháp) và **Menu** (Công thức, Nhân bản, Lưu mẫu, Sửa, Xóa) nổi ở góc dưới màn hình (`OverlayEntry` gốc). Ca thứ 2+: "Dùng phân thuốc còn lại của ca trước" → ẩn danh sách vật tư, chỉ còn một dòng; bật thêm **Pha thêm** → sửa số lượng từng loại (mặc định bằng ca trước) rồi Lưu. Khoảng cách các dòng chi tiết gọn hơn.
- **Thanh chức năng + thanh lọc** (`FunctionBarLayout`): thanh lọc (tuần / tháng / khoảng ngày ở Nhật ký, mức tồn ở Kho, kỳ ở Tiền, bộ lọc Thư viện) đi cùng thanh chức năng, ở dưới hoặc trên theo Cài đặt; thanh lọc tự thu gọn khi cuộn xuống (không thu gọn khi gần cuối trang để tránh giật). Trạng thái Tuần / Tháng nằm ở `state/diary_view.dart`.
- **Thanh điều hướng**: nền đặc phía dưới được bỏ (`Scaffold.extendBody`), nội dung chạy xuống sau thanh (thấy qua blur); các danh sách chừa chỗ bằng `MediaQuery.paddingOf(context).bottom`; quầng sáng mờ quanh thanh và nút +.
- **Nút +**: chạm mở thẳng trang thêm khi trang có đúng một việc thêm (Nhật ký → ca; Kho → Phân thuốc / Vật tư theo tab con; Tiền → Trả công / Chi phí theo tab con), còn lại mở menu lớn; nhấn giữ luôn mở menu.
- **Thư viện ảnh**: vuốt một ngón từ dưới lên (hoặc nút Thông tin) mở bảng thông tin mặt hàng / ca chứa ảnh (`photo_info.dart`).
- **Form Thêm ca**: Ca dài ngày ngay dưới Ngày làm; "Dùng công thức" và "Phân thuốc / vật tư" chung một hàng.
- **Cài đặt**: ô tìm kiếm + nút Home ở đáy màn hình; Loại công việc chuyển sang tab Vườn cùng hai mục mới **Nhóm phân thuốc** / **Nhóm vật tư** (thêm, đổi tên — mặt hàng đổi theo, xóa — mặt hàng về "Khác"; 3 nhóm lọc theo loại việc có khóa). Nhóm tự thêm lưu ở `app.itemGroups.<loại>`.
- **Hôm nay**: lời chào không nền (nhiệt độ hiện tại, mưa, nơi); thẻ Dương lịch & Âm lịch lớn (ô ngày, âm lịch, Can Chi, tiết khí hiện tại "từ dd/mm" và tiết kế tiếp); "Thời tiết tuần này" kéo ≥ 2 hàng hiện mỗi ngày một dòng (≥ 4 hàng: hai dòng, kèm tóm tắt TB / mưa). Tiết khí nay tính theo ngày chứa thời điểm giao nhau (Tiểu tuyết 22/11, Đại tuyết 07/12/2026).

## Chỉnh sửa theo phản hồi (bản 2.2.0, build 5)

- **Bàn phím**: bảng chi tiết co lại phía trên bàn phím (`openDetail`), form dùng `showFormSheet` (đã có đệm); `KeyboardScope` (bọc ở `app.dart`) ẩn bàn phím khi cuộn tay mà ô đang nhập còn trống. Nút nổi của Chi tiết ca ẩn khi bàn phím mở hoặc có trang / hộp thoại khác phủ lên (`RouteDepthObserver`).
- **Chi tiết ca**: luôn hiện đủ 4 nút trạng thái (ca tương lai chỉ khóa Đang làm / Đã làm / Kết thúc); bật "Dùng phân thuốc còn lại" thì "Pha thêm" mặc định tắt; Menu xếp dọc, bấm lần nữa đóng.
- **Thanh công cụ** (`shell_tools.dart`): thêm **Nhắc lại** (chọn ca cũ → chọn ngày → tạo ca Chưa làm bản sao + thông báo 7h sáng ngày đó, `NotificationPort.scheduleOnce`); (2.22.0: bỏ Hoàn tác / Làm lại; Kỷ niệm → Lịch sử; Cẩm nang / Công thức ẩn mặc định, bật ở Cài đặt › Vườn); giữ lâu một nút → hộp thoại kéo thả đổi thứ tự (`ui.toolOrder`).
- **Thanh điều hướng**: Cài đặt mới trong `AppSettings`: `hideNavOnScroll`, `navBlur`, `navOpacity`, `pageAnimSpeed` (Chậm / Vừa / Nhanh, mặc định Vừa = 420 ms), `dateFormat`. Icon nút Hôm nay đổi theo ngày / đêm (`today_icon.dart`: nắng, mây, mưa, giông ban ngày; pha trăng theo ngày âm ban đêm).
- **Bố cục thanh nổi** (`FunctionBarLayout`): khi thanh chức năng ở dưới (điện thoại), các thanh nổi trên thanh điều hướng và đè lên nội dung; nội dung nhận đệm đáy qua `MediaQuery` nên không bị che và không hở. Cuộn xuống thanh trượt + mờ đi mà KHÔNG đổi kích thước vùng cuộn (hết giật khi kéo nhanh tới cuối); tới cuối trang thì hiện lại. Bàn phím mở thì thanh nhường chỗ.
- **Chip không dấu tích** (`chipTheme.showCheckmark = false`) → bấm không làm đổi chiều rộng.
- **Hôm nay**: Ca làm dự kiến tự co (`DashTileDef.autoH`): 1 ca hoặc nhiều ca trùng tên → 2×1; 2-3 ca khác tên → 2×2; thẻ Lịch và Mặt trời & mưa dàn đều lấp đầy ô.
- **Cài đặt**: "Xóa dữ liệu mẫu" (DemoSeeder ghi lại id các hàng do nạp mẫu tạo ra ở `ui.demoIds`, xóa mềm đúng chúng); bảng phối màu 5 vai trò (2.22.0, xem docs/01); Định dạng ngày (dd/mm/yyyy, dd-mm-yyyy, yyyy-mm-dd, dd/mm, d/m/yy — `VnFormat.dateStyle`); bấm giữ rồi kéo để đổi vị trí mục (điện thoại và màn rộng).
- **Nhật ký › Tuần**: tiêu đề + số ca luôn hiện đủ, các nút nhỏ lại, thêm ẩn ngày không có ca; **Tháng** cố định khi nội dung vừa màn hình.
- **Kho**: thanh lọc gọn (Mức tồn ▾ · Thẻ/Bảng · Xem & xếp) dàn đều, "Xem & xếp" là bảng trượt lên; chạm Giá trị tồn → xem tất cả; ô tìm kiếm ở dưới khi thanh chức năng ở dưới.
- **Thư viện**: 4 chip nguồn bằng nhau; Ngày / Tuần / Tháng sát thanh điều hướng; mọi nhãn gom vào 1 nút.
- **Tiền**: một hàng Tuần / Tháng / Vụ 3 nút bằng nhau (bấm lại nút đang chọn → chọn ngày đầu / vụ; không còn ◀ ▶, Tùy chỉnh, khung `RangeSetupDetail`); Thống kê dùng chung `PeriodBar` ở cả 3 tab, Nhật ký › Ca làm dùng `PeriodBar(shifts: true)` (Tổng kết mùa gộp vào Tổng kết khi kỳ Vụ); **Xuất dữ liệu** nằm trong menu giữ nút + (chỉ ở Thống kê › Tổng chi).

## Bản 2.3.x – 2.4.0 (build 6–14)
- **Thanh nổi & cuộn** (`app_shell.dart`, `auto_hide_bar.dart`): `_onScroll` ẩn thanh khi cuộn xuống (> 8 px, kể cả trang ngắn), hiện lại khi cuộn ngược ≥ 70 px hoặc về đỉnh; kéo quá cuối trang thì ẩn luôn. Đệm đáy chỉ đổi MỘT lần khi thanh ẩn/hiện (ẩn → sát đáy, chừa 12 px; không đổi theo từng khung hình để khỏi giật). `BarCollapse` bỏ cắt khi hiện đủ để không cắt quầng sáng.
- **Nút lên đầu trang** (`ui.scrollTop`, Cài đặt › Cử chỉ): hiện ở cuối trang đủ dài. Điện thoại: sát đáy, chỉ khi thanh chức năng đã ẩn (Hôm nay luôn hiện). Màn rộng: góc dưới vùng nội dung. `scrollTopShownProvider` cho nút tìm kiếm Kho nằm cao hơn.
- **NavPillSurface** (`glass.dart`): viên kính dùng chung (viền, quầng sáng, blur) cho thanh điều hướng, thanh tìm kiếm và nút Home của Cài đặt.
- **Hôm nay**: `DashTileDef.trim` rút ngắn ô lời chào, thẻ canh giữa.
- **Nhớ kiểu xem** (`view_memory.dart`): ngoài tab/tab con/Kho còn nhớ chiều tuần + ẩn ngày trống (Nhật ký), loại kỳ + Thống kê con (Tiền), nguồn/nhóm/thứ tự (Thư viện). Không nhớ ngày/kỳ cụ thể.
- **Cửa sổ cập nhật, Có gì mới (2.36.1)**: `release_window.dart` (`showReleaseWindow`, `ReleaseLayout`), dùng ở `update_dialog.dart` và `changelog_page.dart` (`WhatsNewView`). Điện thoại gần kín màn hình, phần đầu (vòng tròn, tiêu đề) to nhỏ theo chỗ còn dư sau khi đo chiều cao các thẻ. Màn lớn (cạnh ngắn từ 600) cao sát cạnh trên dưới, rộng tối đa 960, hai cột: phần đầu bên trái, nội dung và nút bên phải. Dung lượng APK lấy từ GitHub (`AppUpdateInfo.sizeBytes`). "Có gì mới" tự hiện một lần mỗi bản trên Android và web (`whatsNewEnabledProvider`, `sys.lastSeenBuild`).
- **Cẩm nang** (`guide_page.dart`, `guide_repository.dart`, `guide_rules.dart`): theo bảng `stage_guides` (stage, anchor `bloom`/`pollination`, fromDay–toDay, task, suggestion). Nạp mẫu lần đầu khi bảng trống hoàn toàn; xóa hỏi xác nhận. 2.22.0: mở từ Cài đặt › Vườn › Cẩm nang (hiện trên thanh công cụ nếu bật). Khối "Hôm nay" hiện giai đoạn + mốc ngày + việc đang/sắp đến hạn trong 7 ngày (`GuideRules.dueSoon`).

## Widget màn hình chính (bản 2.20.0, build 65 – Android)
- **Số liệu** (`lib/domain/services/home_widget_rules.dart`): `HomeWidgetRules.build` (thuần, có test) tính thống kê tháng này (`MoneyPeriod` tháng, `CostStats`, `LaborLedger`), ca hôm nay (tối đa 6) và thời tiết (`WidgetWeather`, `weatherIcon`) → bộ khóa `w.*` là chuỗi đã định dạng.
- **Ghi & vẽ lại** (`lib/data/system/home_widget_sync.dart`): `HomeWidgetSync.load` đọc DB qua `FarmQueries` (`.first`) + cache Open-Meteo / `weather_daily`; `push` gọi `HomeWidget.saveWidgetData` + `updateWidget(qualifiedAndroidName)` cho 3 provider. Dùng chung cho app đang mở và isolate nền (không Riverpod).
- **Trong app** (`lib/ui/shell/home_widget_host.dart`): `HomeWidgetHost` bọc `AppShell` (dưới `DayReminderHost`), nghe các provider dữ liệu → gom 2 giây → `refresh`; đọc `initiallyLaunchedFromHomeWidget` / `widgetClicked`, `WidgetLink.parse` (`farmdiary://widget/...`) → `performQuickAdd`, `goTo(tab)` hoặc mở chi tiết ca. `homeWidgetEnabledProvider` (test tắt).
- **Lần mở đầu (2.32.0):** `widgetRefresh` chờ 15 phút mới chạy lần đầu; `AppDatabase.onCreate` tạo trọn trong một giao dịch và bỏ chỉ mục sót, `busy_timeout` 5 giây. Trước đó app và tác vụ nền cùng tạo CSDL trên máy cài mới có thể làm hỏng CSDL.
- **Nền** (`background_tasks.dart`): thêm tác vụ định kỳ `widgetRefresh` 1 giờ (`runWidgetJob`: đặt ngôn ngữ theo `ui.lang`, tải thời tiết nếu có tọa độ, `HomeWidgetSync.refresh`); `dailyClose` cũng làm mới widget.
- **Android** (`android/app/src/main/kotlin/vn/farmdiary/farmoducer/widget/`): `WidgetKit` (mở app bằng `HomeWidgetLaunchIntent`, đọc khóa an toàn), `StatsWidgetProvider`, `QuickAddWidgetProvider`, `TodayWidgetProvider` (kế thừa `HomeWidgetProvider`); layout `widget_stats|quick_add|today.xml`, info `xml/widget_*_info.xml`, đăng ký `<receiver>` trong `AndroidManifest.xml`.
