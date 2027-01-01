# Tài chính: Công nợ, Chi phí khác, Thống kê & Tổng kết mùa

Trang **Tiền** gồm 2 tab: **Công · Chi phí**. Từ 2.17.0 thống kê nằm ở tab chính **Thống kê** (thứ 4 trên thanh điều hướng) gồm 3 tab con: **Việc** (thống kê ca làm, chuyển từ Nhật ký) · **Tổng chi** (chuyển từ Tiền) · **Tổng kết** (gộp cả Tổng kết mùa từ 2.18.0).

**2.28.0 (màn lớn đặt ngang):** kỳ (`PeriodBar`), Công / Chi phí và Trả công là nút nổi góc dưới, cùng kiểu với Kho.

**Thanh lọc chung (2.19.0):** cả 3 tab Thống kê và trang Tiền dùng cùng một `PeriodBar` — **một hàng Tuần / Tháng / Vụ** (bỏ hàng ◀ kỳ ▶ và nút Tùy chỉnh), cùng `moneyPeriodProvider` — đổi kỳ ở tab nào thì các tab khác theo. Bấm nút lần đầu: chuyển kỳ; **bấm lại nút đang chọn**: Tuần/Tháng mở lịch chọn **ngày đầu** (Tuần = 7 ngày; Tháng = đủ số ngày của tháng chứa ngày đầu, `MoneyPeriod.monthEnd`: 7/2 → 6/3, 31/1 → 2/3), Vụ mở danh sách vụ đã ghi. Nút đang chọn hiện nhãn ngắn ("Tuần này", "07/12–13/12", "Tháng này", "11/2026", tên vụ) + ▾. Mỗi loại nhớ riêng ngày / vụ đã chọn (`weekFrom`, `monthFrom`, `season`). Màn rộng: `periodStripActions()`. Nhật ký › Ca làm dùng cùng widget với kỳ riêng (`PeriodBar(shifts: true)`, `shiftPeriodProvider`).

**Bấm ô mở danh sách (2.18.0):** ô về ca (số ca, chi ca làm, từng trạng thái, tưới, theo loại việc, bình quân / ca) → danh sách ca (`stats/stat_lists.dart` → `showShiftListSheet`, bấm ca mở chi tiết); ô về tiền (chi phí gộp, 12 tháng, bình quân / cây, so cùng kỳ) → bảng *Tổng chi* 4 cụm Phân thuốc / Vật tư / Công / Chi phí khác (`CostBreakdownKind.all`).

## 1. Tab Công & Trả công (`labor` + `payments`)
- **Bộ lọc kỳ:** Xem theo `Tuần / Tháng / Vụ` (bấm lại nút đang chọn để chọn ngày đầu / vụ). 2.28.0: Thống kê có thêm kỳ `Ngày` (`MoneyPeriodKind.day`, mọi tab dùng chung); Nhật ký và Tổng quan chỉ có Tuần / Tháng / Vụ (`MoneyPeriodKind.ranges`).
- **Hai góc nhìn:**
  - **Theo tên người làm:** Mỗi người một thẻ hiển thị 3 chỉ số chính: **Công** (trong kỳ) – **Trả** (trong kỳ) – **Còn** (tổng nợ thực tế còn phải trả). Bấm xổ ra *Danh sách các ngày công* (hiển thị trạng thái *Đã trả* / *Chưa trả*) và *Các lần thanh toán* (bấm để sửa).
  - **Theo loại công việc:** Gom nhóm theo đầu việc (Cắt cành, Đánh cỏ, Phun thuốc…), hiển thị tổng tiền, số công, số người và chi tiết từng ngày công.
- **Form Trả tiền công:**
  - Chọn người nhận từ danh sách người đã có công → hiển thị danh sách các ngày công **chưa trả** (có nút `Chọn tất cả / Bỏ chọn tất cả`).
  - Tích chọn các ngày công cần thanh toán → tự động cộng tổng tiền công và đánh dấu đã trả cho các dòng công đó (xóa phiếu trả thì các ngày công tự mở lại thành chưa trả).
  - Có ô **Trả nợ riêng** (không trừ vào công phát sinh trong kỳ).

## 2. Tab Chi phí khác (`expenses`)
- **Danh mục chi phí:** `Điện`, `Xăng`, `Dầu` (giữ tương thích dữ liệu cũ có nhãn *Xăng dầu*), `Sửa chữa`, `Thuế đất`, `Lãi vay`, `Khác`.
- **Hiển thị:** Dùng chung thanh chọn kỳ với tab Công; chuyển đổi xem **Theo loại** hoặc **Theo ngày**.
- Hiển thị thẻ tổng hợp (*Tổng chi · Số khoản · Bình quân*), bên dưới là danh sách từng loại/ngày kèm số tiền, tỷ trọng `%` và danh sách khoản chi xổ ra (bấm để sửa/xóa).

## 3. Thống kê › Tổng chi
Từ 2.18.0 bỏ nút chuyển Tiền chi / Tổng kết mùa; Tổng kết mùa nằm trong tab **Tổng kết** khi chọn kỳ **Vụ** (mục 3.2).

### 3.1 Tiền chi
- **Đã mua / Đã dùng (2.16.0):** nút chuyển đầu tab Thống kê (`costByPurchaseProvider`, nhớ ở `ui.view.stats.basis`, mặc định **Đã mua**). Đã mua: phân thuốc & vật tư = tổng phiếu nhập kho (`stock_moves.nhap`, `qty × unitCost`) theo ngày phiếu, gồm cả hàng chưa dùng (`FarmQueries.watchPurchaseFacts`). Đã dùng: theo ca (như cũ). Không cộng cả hai; công luôn theo ca. Áp dụng cho Chi phí gộp, biểu đồ 12 tháng, bình quân/cây, so cùng kỳ, Tổng kết mùa, bảng chi tiết theo cụm (Đã mua: dòng = lần nhập, chạm mở mặt hàng) và ô chi phí ở Hôm nay (`statsCostFactsProvider`). *Bình quân / ca* vẫn theo tiền ca.
- **Biểu đồ chi phí 12 tháng gần nhất:** Chuyển đổi giữa biểu đồ **Cột** và **Tròn** (`fl_chart`), chia 3 nhóm màu: *Phân thuốc*, *Vật tư*, *Công*.
- **Nút biểu đồ tròn từng ô (2.29.0):** góc phải ô có nút đổi danh sách ↔ biểu đồ tròn tỉ trọng (`PieToggle`, `SharePie` trong `ui/widgets/share_pie.dart`), nhớ từng ô ở `ui.view.stats.pie`. Có ở: Việc (Trạng thái ca, Theo loại việc), Tổng chi (Chi phí gộp, Công theo việc, Chi phí khác theo loại), Tổng kết (Việc đã làm, Phân thuốc & vật tư, Chi phí, Công, Theo hạng của vụ). Quá 6 phần gộp vào "Khác". Ô chỉ có một con số thì không có nút.
- **Tổng hợp chỉ số trong kỳ:**
  - Chi phí phân thuốc & vật tư (tính từ các ca `Đã làm` và `Đang làm`, không tính ca `Chưa làm`);
  - Công làm (tổng công ngày & tổng tiền, chi tiết theo từng loại việc);
  - Chi phí khác theo loại;
  - **Chi phí gộp**, **Bình quân chi / cây** (chia theo tổng số cây kinh doanh của vườn) và **So sánh cùng kỳ**.
- **Bấm ô xem chi tiết theo cụm (2.15.1):** ô *Phân thuốc & vật tư*, *Công làm*, *Chi phí khác* (và 2 thẻ *Công làm theo việc*, *Chi phí khác theo loại*) mở bảng trượt lên (`cost_breakdown_sheet.dart`, `CostBreakdown.of`), theo kỳ đang chọn:
  - **Đã mua + Theo mặt hàng (2.18.0):** mọi cụm mặc định thu gọn, đầu cụm là tiền đã nhập trong kỳ (*Đã nhập X · n lần*); mở ra có 2 dòng **Đã nhập** (lượng · tiền) và **Còn lại** (tồn hiện tại · giá trị = tồn × giá bình quân). Chạm dòng mở mặt hàng (lịch sử nhập / xuất).
  - Phân thuốc & vật tư: gom **Theo mặt hàng** (tổng số lượng + đơn vị, số ca; dòng = ca đã dùng) hoặc **Theo nhóm** (nhóm rỗng → Phân thuốc / Vật tư; dòng = mặt hàng).
  - Công làm: **Theo việc** (dòng = người làm · số công) hoặc **Theo người làm** (dòng = việc).
  - Chi phí khác: theo loại, dòng = từng khoản.
  - Mỗi cụm: tổng tiền, % và thanh tỉ lệ; chạm để mở/đóng (mặc định mở cụm lớn nhất). Chạm dòng ca → chi tiết ca; dòng chi phí khác → form sửa.
  - `CostFact` mang thêm `shiftId, itemId, name (mặt hàng / người làm), group, qty, unit`.
  - **Đủ mọi mặt hàng / nhóm (2.15.2):** gom theo mặt hàng / nhóm luôn có mọi mặt hàng trong kho (kể cả tự tạo, chưa dùng trong kỳ → cụm 0 đ ở cuối, ghi *Chưa dùng trong kỳ*). Nhóm rỗng → *Khác*; nhóm so khớp bỏ khoảng trắng, hoa/thường.
- **Không tính trùng ca dùng lại (2.15.2):** tiền và lượng phân thuốc / vật tư (thống kê, `Shift.materialCost`, lượng dự kiến dùng) chỉ tính ca có trừ kho — bỏ ca thứ 2+ của chuỗi chỉ *Dùng phần còn lại của ca trước* mà không *Pha thêm* (điều kiện SQL `FarmQueries._deducts` khớp `ShiftSeries.deductsStock`). Công làm của ca đó vẫn tính.

### 3.2 Tổng kết mùa vụ (`seasons`, `harvest_batches`, `harvest_grades`)
- Thống kê › Tổng kết, kỳ **Vụ**: thẻ *Thu hoạch* thành phần Tổng kết mùa (`SeasonHarvestSection`), bấm lại nút Vụ để chọn vụ. Chưa có vụ: các đợt chưa gắn vụ.
- **Ghi nhận đợt thu hoạch:** Tự động đánh số thứ tự đợt (`batchNo`), chọn ngày cắt, lô/chu kỳ, điền sản lượng (`kg`) và đơn giá (`pricePerKg`) theo 5 phân hạng chuẩn:
  - **Hạng A**, **Hạng B**, **Hạng C**, **Hạng Dạt**, **Hạng Kem**.
- **Tổng hợp lợi nhuận vụ:** Tổng sản lượng thu hoạch, tổng doanh thu, tổng chi phí toàn vụ (phân thuốc + vật tư + công + chi phí khác) và **Lợi nhuận ròng** của vụ.

## 4. Xuất dữ liệu ra PDF (2.35.0, thay Markdown và Excel của 2.34.0)
- Mở từ *Cài đặt › Vườn › Xuất dữ liệu* hoặc giữ nút + ở Thống kê › Tổng chi (`ui/forms/export_dialog.dart`). Nhớ lựa chọn cuối (`ui.export.*`).
- **Kỳ** (`ExportPeriod`): sáu nút trên một hàng: Tuần, Tháng, Năm, Vụ (◀ ▶ để lùi / tiến), Tất cả, Tùy chỉnh (từ ngày, đến ngày).
- **Mỗi lần xuất một mục, ra một file PDF** (`ReportSection`), không gộp chung:
  - **Ca làm:** tick từng ca (mở ra chọn sẵn hết). Mỗi ca gồm: giờ, loại việc, lô, giai đoạn, thời tiết; phân thuốc theo thứ tự pha, công thức, nước pha; công làm; tổng chi; ghi chú; ảnh của ca.
  - **Phân thuốc** (gồm vật tư): tick từng mặt hàng có dùng hoặc có phiếu kho trong kỳ (kỳ Tất cả: mọi mặt hàng). Mỗi mặt hàng: thành phần, liều, cách ly, tồn, các ca đã dùng, phiếu nhập / xuất / kiểm kê, ảnh.
  - **Chi phí, công:** tổng chi, chi phí khác, tiền mua phân thuốc / vật tư, công nợ từng người, công theo ngày, các lần trả.
- Tổng chi tính theo **đã mua**, số đã dùng ghi ở dòng chú thích, không cộng chung. Ca Chưa làm ghi *Dự kiến chi*. Ca chỉ dùng phần còn lại của ca trước không tính tiền phân thuốc. Tồn kho, còn nợ là số tại ngày xuất.
- **Dàn trang cho gọn** (`ReportPdf`, Ca làm và Phân thuốc): từ 2 ảnh thì **trang ngang**, chữ trái, ảnh phải, lưới 1–3 cột tự chọn cho ảnh to nhất, tối đa 9 ảnh cạnh chữ, dư sang trang sau; 1 ảnh thì trang dọc, ảnh co theo chỗ trống; không ảnh thì nhiều ca chung một trang dọc, ca không đủ chỗ chuyển nguyên sang trang sau. Chữ dài quá nửa trái thì nối sang trang sau. Thứ tự theo ngày giữ nguyên.
- **Kèm ảnh:** ảnh nằm ngay trong ca / mặt hàng. Ảnh chỉ còn trên Drive thì tải về trước (bấm *Bỏ qua tải ảnh* để dừng). Tổng ảnh gốc quá 40 MB: ảnh cũ hơn dùng ảnh nhỏ.
- **Ẩn tên người làm:** thay bằng Người 1, Người 2…, kể cả trong ghi chú.
- Chữ trong PDF là chữ thật (nhúng phông Roboto ở `assets/fonts/`) nên chép, tìm và đưa cho Gemini đọc được; nội dung luôn bằng tiếng Việt. Không đưa vào: vị trí vườn, địa chỉ Web App, mã khóa đồng bộ.
- *Chia sẻ PDF* mở bảng chia sẻ của máy; *Lưu về máy* hỏi nơi lưu (web: tải xuống).
- **Bản web (2.35.0):** hai bước, bấm *Tạo file PDF* rồi mới *Chia sẻ* / *Lưu về máy* (trình duyệt chỉ cho mở bảng chia sẻ ngay khi vừa bấm). iPhone / iPad chỉ có *Chia sẻ / Lưu*, chọn "Lưu vào Tệp" để cất file; không dùng tải xuống vì iOS mở file ngay trong khung app và làm mất kết nối CSDL.

## Thống kê › Tổng kết (2.17.0, đổi 2.18.0)
- Theo kỳ chung Tuần / Tháng / Vụ (bỏ Năm, bỏ Tùy chỉnh). So với **kỳ trước** (`MoneyPeriod.previous`): 7 ngày ngay trước / 1 tháng trước (cùng ngày đầu) / vụ cũ hơn; vụ đầu tiên không có kỳ trước.
- Bấm thẻ: Tổng quan / Việc → danh sách ca; từng loại việc → ca loại đó; Phân thuốc → bảng phân thuốc & vật tư; Tổng chi → bảng Tổng chi 4 cụm; Công làm → bảng công; Hình ảnh → Thư viện.
- Gộp dữ liệu của Việc + Tổng chi (`domain/services/recap_rules.dart` → `Recap.build`, `state/recap_state.dart`), mỗi mục một thẻ:
  - **Tổng quan**: ca đã làm, ngày làm, tổng chi, % so với kỳ trước, ca chưa làm, thu hoạch.
  - **Việc đã làm**: số ca theo loại việc (thanh tỉ lệ), tổng thời gian tưới.
  - **Phân thuốc đã dùng**: lượng + tiền theo ca (luôn theo Đã dùng, không tính ca dùng lại thuốc dư), 8 mặt hàng nhiều nhất.
  - **Tổng chi**: Phân thuốc / Vật tư / Công / Chi phí khác (% trong kỳ), tổng, kỳ trước tăng / giảm; phân thuốc & vật tư theo nút Đã mua / Đã dùng.
  - **Công làm**: số người, số công, tiền; người làm nhiều nhất.
  - **Thời tiết**: tổng mưa, ngày mưa (>= 1 mm), nhiệt độ thấp – cao (bảng `weather_daily`, không gồm dự báo).
  - **Thu hoạch**: sản lượng, doanh thu, lãi tạm (doanh thu - tổng chi). **Hình ảnh**: số ảnh trong kỳ, nút mở Thư viện.
- Nút chỉnh (góc phải tiêu đề) bật / tắt từng mục, lưu cục bộ khóa `ui.recap.hidden`. Màn rộng xếp thẻ 2–3 cột.
- Xuất dữ liệu (menu giữ nút +) chỉ hiện ở **Thống kê › Tổng chi**.
