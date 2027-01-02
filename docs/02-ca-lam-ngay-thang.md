# Tính năng Ca làm, Ngày tháng, Chu kỳ & Công thức pha

## 1. Quy tắc Ngày tháng & Múi giờ
- Lưu chuỗi chuẩn **`YYYY-MM-DD`** theo giờ Việt Nam (`UTC+7`).
- Tuần bắt đầu từ **Thứ hai** (`T2` → `T7`, `CN`).
- Hiển thị: `dd/mm/yyyy` hoặc `dd/mm`.
- **Giờ mặc định khi tạo ca:** Sau `21:00`, ngày mặc định của ca mới là **ngày hôm sau** (trừ khi người dùng đang chọn một ngày cụ thể trên lịch Nhật ký).
- **Ca ở tương lai:** Luôn ở trạng thái `Chưa làm`, không cho phép đặt `Đang làm` hay `Đã làm` và **không trừ kho**.

## 2. Chu kỳ Canh tác & Tuổi trái
- **Ngày làm bông:** Đếm số ngày từ `bloomStartDate` (bảng `cycles`).
- **Tuổi trái:** Đếm số ngày từ `pollinationDate` (xổ nhụy). Dự kiến thu hoạch từ **+105 đến +120 ngày**.
- **6 giai đoạn sinh trưởng (tự đề xuất theo tháng thứ N của vụ hoặc tuổi trái ≥ 120 ngày → Thu hoạch):**
  1. `phuc_hoi`: Phục hồi (tháng 1–2)
  2. `tich_tru`: Tích trữ dinh dưỡng (tháng 3–4)
  3. `nuoi_bong`: Nuôi bông xổ nhụy (tháng 5–7)
  4. `nuoi_trai`: Nuôi trái (tháng 8–10)
  5. `vao_com`: Vào cơm (tháng 11)
  6. `thu_hoach`: Thu hoạch (≥ 120 ngày sau xổ nhụy)

## 3. Vòng đời Ca làm & Chuỗi ca dài ngày (`ser`)
- **Nguyên tắc cốt lõi:** **Mỗi bản ghi ca = 1 ngày làm việc.**
- **Tạo ca dài ngày:** Khi tích *"Ca dài ngày"* và nhập số ngày `n` → hệ thống sinh sẵn chuỗi `n` bản ghi ca cho từng ngày liên tiếp, liên kết qua trường `shifts.ser = {id, i, n, useLeft, more}` (`i` từ `1` đến `n`).
  - Mỗi ca trong chuỗi sao chép thông tin chung, vật tư và công từ ca gốc.
  - Nhãn hiển thị tự động gắn thêm: `(n ngày - ca đầu tiên)`, `(n ngày - ca thứ k)`, hoặc `(n ngày - ca cuối cùng)`.
  - Nếu có *"Nhắc lại việc"* (7–10–14 ngày), ngày nhắc tính từ ca cuối cùng của chuỗi.
- **4 trạng thái ca (`shSt`):**
  1. **Chưa làm** (`pend && !doing` | Màu đỏ `#D32F2F`): Chưa trừ kho.
  2. **Đang làm** (`pend && doing` | Màu xanh dương `#1E88E5`): **Đã trừ kho**.
  3. **Đã làm** (`!pend` | Màu xanh lá `#2E7D32`): Đã trừ kho.
  4. **Kết thúc sớm** (`som = true` | Màu cam `#EF6C00`): Đã trừ kho cho ca hiện tại và **xóa mềm toàn bộ các ca `Chưa làm` phía sau trong cùng chuỗi**.
- **Thứ tự sắp xếp trong ngày:** `Đang làm` → `Chưa làm` → `Đã làm` → `Kết thúc sớm` (cùng trạng thái xếp theo `updatedAt`).
- **Quy tắc pha thuốc cho ca thứ 2 trở đi trong chuỗi:**
  - Có 2 công tắc: *"Dùng phân thuốc còn lại của ca trước"* (`useLeft`) và *"Pha thêm (như ca trước)"* (`more`).
- **Thời tiết Nắng / Trời trong (2.18.0):** lựa chọn đầu danh sách thời tiết của ca; chọn tay thì thay nhãn *Mưa* tự động theo Open-Meteo (mưa >= 1 mm) khi thực tế không mưa. Chữ cũ có *nắng / trời trong / quang* cũng đọc thành Nắng.
- **Làm tiếp khi còn thuốc dư (2.17.0):** Ca 1 ngày (hoặc ca cuối của chuỗi) có phân thuốc / vật tư → chi tiết ca có nút gọn *Dư thuốc* (2.18.0; và mục *Dư thuốc* trong menu). Chọn ngày (mặc định hôm sau) → `ShiftRepository.continueLeftover`: ca đó thành chuỗi (`ser.id` = id ca đầu, mọi ca cập nhật `n`), ca mới chép lô / việc / công / phân thuốc, bật sẵn `useLeft = true, more = false` → không trừ kho, không tính trùng chi phí. Muốn pha thêm thì bật *Pha thêm* ở ca mới. Còn dư tiếp thì bấm lại trên ca mới; chỉ ca cuối chuỗi mới làm tiếp được.
  - **Dư theo loại (2.29.0):** ca chỉ có phân thuốc → nút *Dư thuốc*; chỉ có vật tư → *Dư vật tư*; có cả hai → hai nút *Dư phân thuốc* và *Dư vật tư* (cả trong menu). Mỗi nút chỉ mang loại đó sang ca sau (`continueLeftover(kind:)`), cùng cơ chế ở trên. Đã mang một loại sang rồi thì nút của loại kia thêm thẳng vào chính ca làm tiếp đó (`addLeftover`, chỉ khi ca đó còn Chưa làm và chưa bật Pha thêm).
  - Nếu chỉ dùng phần còn lại mà không pha thêm (`dedOn = false`) → **không trừ kho**.
- **Sửa 1 ca trong chuỗi:** Hỏi người dùng có áp dụng thay đổi cho các ca `Chưa làm` phía sau trong chuỗi không (không tự ghi đè số lượng thuốc đã chỉnh riêng).

## 4. Ca quá hạn (từ 2.14.0 — BỎ tự dời ca lúc 23h)
- Trạng thái ca (`shifts.status`) đồng bộ thật qua Sheet (Apps Script ≥ 1.15.0); không còn suy ra từ nhắc `rm_<id>_plan` (chỉ dùng cho hàng cũ trên Sheet chưa có cột status).
- **Không máy nào tự đổi ngày / trạng thái ca** (trước đây chốt 23h dời ca Chưa làm sang hôm sau → mỗi máy dời một kiểu, dồn ca). `runDailyRollover` không còn được gọi.
- Ca `Chưa làm` có ngày < hôm nay: ô ca hiện nhãn đỏ **`Quá hạn N ngày`**; chạm nhãn = **Dời sang hôm nay** (`moveToToday` → `ShiftRules.moveTo`): dời ca này và các ca `Chưa làm` phía sau trong chuỗi cùng số ngày. Là thao tác của người dùng nên đồng bộ như mọi lần sửa.
- Việc hệ thống sau mỗi lần đồng bộ thành công: `reconcilePlans` (khớp nhắc ca dự kiến) + `repairStock` (hoàn kho ca Chưa làm lỡ bị trừ) — ghi qua `DbWrites.run` như mọi lần ghi khác.

### Bỏ Hoàn tác / Làm lại (2.22.0)
- Không còn Hoàn tác / Làm lại (bỏ bảng `undo_steps`, `undo_entries` ở CSDL v4). Mọi nút Xóa đều hỏi xác nhận (`confirmDelete`, "Không hoàn tác được.").

### Lịch sử › Việc gần nhất (2.22.0)
- Nút Kỷ niệm thành **Lịch sử** (icon `history`), 3 chế độ: **Việc gần nhất** (mặc định) · Dòng thời gian · Theo mốc.
- Việc gần nhất (`domain/services/recent_work.dart`): mỗi loại việc một thẻ — lần gần nhất (ngày, "N ngày trước"), số lần trong 30 ngày và trong vụ hiện tại; chạm mở rộng: tổng số lần, số lần theo tháng (ô Tổng + 5 tháng gần nhất, lưới 3 cột đều, 2.36.0), danh sách ca (tối đa 30). Chỉ tính ca đã làm (khác Chưa làm) và không ở tương lai.

## 5. Các chế độ xem Nhật ký & Form Ca làm
- **4 chế độ xem Nhật ký:**
  - **Tháng:** Lưới lịch cố định 6 hàng (42 ô); hàng Thứ dạng viên thuốc màu chủ đạo, CN chữ đỏ; ngày tháng trước/sau làm mờ. Điện thoại hiển thị chấm tròn màu trạng thái (6 px) trong ô ngày; màn hình lớn hiển thị tên ca. Bên dưới là danh sách *"Ca làm trong ngày (n)"*. Trang cuộn như mọi trang, luôn kéo được kể cả khi vừa màn hình (2.16.2 bỏ `_FitScrollPhysics` — khóa cuộn khi vừa khít làm thanh ẩn rồi không vuốt lại được).
  - **Tuần:** 7 thẻ ngày, đếm số ca đã làm / dự kiến, nút đổi chiều sắp xếp `T2→CN` / `CN→T2`.
  - **Chọn ngày đầu (2.19.0):** bỏ hàng ◀ ▶. Bấm lại tab **Tuần** (đang chọn) hoặc bấm ô khoảng ngày đầu trang → lịch chọn ngày đầu, xem 7 ngày từ ngày đó (`DiaryWeekNotifier.pick`). Bấm lại **Tháng** / ô tháng đầu trang → chọn ngày đầu, xem đủ số ngày của tháng chứa ngày đó (7/2 → 6/3; lịch 6 hàng từ thứ Hai của tuần chứa ngày đầu, ngày ngoài khoảng làm mờ). Vuốt ngang vẫn sang 7 ngày / 1 tháng kế; bấm nhanh 2 lần vào ô đầu trang hoặc nút Tuần / Tháng thì về tuần này / tháng này (2.36.0, `TapTwice`, thay hai nút "Về…"). Các nút nhắc ca / đổi chiều / ẩn ngày trống nằm ở đầu nội dung Tuần.
  - **Màn lớn (2.28.0):** Tuần xếp ngày thành cột dọc bên trái, ca ở bên phải (`_WeekAgenda`). Tháng: đáy lịch ngang đáy thanh điều hướng; mở một ca thì danh sách ca trong ngày vẫn hiện ở trên, đổi ngày thì đóng chi tiết ca cũ. Nút lọc Ca làm: Đã làm xanh lá, Đang làm xanh dương, Chưa làm đỏ (`_filterColor`).
  - **Chi tiết ca (2.28.0):** 3 ô `ShiftCostStats` chạm được: Chi phí ca (phân thuốc và vật tư đã dùng), Công (người làm), Tổng (sang Thống kê › Tổng kết của ngày làm ca).
  - **2.28.0 (màn lớn đặt ngang):** nút của Tuần và Ca làm (kỳ, trạng thái) là nút nổi góc dưới (`FloatArea`), không còn trong thanh điều hướng hay đầu trang.
  - **Ca làm (2.19.0):** thanh kỳ **Tuần / Tháng / Vụ** dùng chung `PeriodBar` (kỳ riêng `shiftPeriodProvider`; bỏ Tất cả và Tùy chỉnh; bấm lại để chọn ngày đầu / vụ). 3 ô lọc trạng thái **Đã làm (gồm Kết thúc sớm) / Đang làm / Chưa làm** (màu trạng thái + số ca trong kỳ) chuyển vào khu thanh lọc, nằm phía nội dung: dưới hàng kỳ khi thanh tab ở trên, trên hàng kỳ khi thanh tab ở dưới. **Mặc định bật cả ba, danh sách chia mục Chưa làm → Đang làm → Đã làm; đầu mục Chưa làm có nút *Quá hạn n* lọc mọi ca Chưa làm đã qua ngày, kể cả ngoài kỳ (2.36.0, `groupByStatus`, `overdueShifts`).** Ô "Ca làm dự kiến · Xem tất cả" ở Hôm nay mở Ca làm với Đang làm + Chưa làm, kỳ từ hôm nay tới hết 1 tháng.
- **Lịch tưới (Hôm nay):** ngày tưới gần nhất chỉ tính ca có loại việc **Tưới** (`tuoi`) Đã làm / Đang làm; **Tưới phân** là bón phân, không tính (sửa ở 2.15.0).
- **Dòng nhắc tưới (2.35.0):** đứng đầu widget *Ca dự kiến* và trang *Ca làm* (khi kỳ đang xem có hôm nay và đang bật Chưa làm), từ trước hạn 1 ngày tới khi tưới. Chạm mở form Thêm ca điền sẵn Tưới, số phút, hôm nay. Chỉ là lời nhắc, không tính vào số ca. Ẩn khi đã có ca Tưới Chưa làm / Đang làm, hoặc chưa từng ghi ca tưới. Mưa từ 10 mm: báo có thể hoãn tưới.
  - **Thống kê công việc** (từ 2.17.0 nằm ở tab **Thống kê › Việc**): Thẻ *Thời gian tưới* (số lần, tổng phút/giờ, trung bình/lần) và thẻ *Số lần làm* theo từng loại việc (bấm vào từng loại mở danh sách các ca tương ứng).
- **Trang thông tin chi tiết ca:**
  - Bấm vào ca bất kỳ (kể cả ca dự kiến ở Hôm nay) luôn mở trang thông tin chi tiết trước.
  - Hiển thị dải ghi chú màu vàng nổi bật ở đầu nếu có ghi chú.
  - Nhóm nút thao tác chia lưới đều (2 nút/hàng cho chữ dài, 3 nút/hàng cho nút ngắn): chuyển trạng thái (`Đang làm`, `Đã làm`, `Kết thúc sớm`, `Chưa làm`), `Công thức`, `Nhân bản`, `Lưu mẫu`, `Sửa`, `Xóa`. Bấm `Sửa` xong `Lưu` hoặc `Hủy` đều quay lại trang chi tiết ca.
- **Form Thêm / Sửa ca làm (bỏ `remindAfterDays` và thời tiết nhập tay):**
  - Thứ tự trường: Lô/khu vực → Hình ảnh (chụp/chọn nhiều, nén, gắn nhãn) → Ngày (mở lịch) → Giai đoạn (tự đề xuất) → Loại công việc → Phân thuốc / Vật tư → Công làm → Ghi chú → Thông tin thêm (chu kỳ ra hoa).
  - **14 loại công việc:** `bo_phan` (Bỏ phân), `tuoi_phan` (Tưới phân), `tuoi` (Tưới), `phun_la` (Phun lá), `phun_than` (Phun thân cành / dưới tán), `xu_ly_benh` (Xử lý cây bệnh), `danh_co` (Đánh cỏ), `tia_canh` (Tỉa cành), `don_canh` (Dọn cành), `don_la` (Dọn lá), `quet_bong` (Quét bông), `cot_canh` (Cột cành), `cot_trai` (Cột trái), `sua_chua` (Sửa chữa).
  - **Chọn nhanh (2.30.0):** cuối hàng lô có nút *Thêm lô*, lưu xong lô mới được chọn luôn. Loại công việc chỉ hiện 6 loại dùng gần đây nhất (`RecentWork`) và các loại đang chọn, bấm *Xem thêm* để mở hết.
  - **Dòng phân thuốc / vật tư (2.30.0):** nhập số lượng xong (Xong trên bàn phím hoặc chạm ra ngoài) thì thu còn một dòng "tên … số lượng đơn vị", chạm vào dòng để sửa. Đơn vị và tồn kho đứng ngoài ô nhập để không che số.
  - **Thứ tự pha (2.31.0):** bấm giữ một dòng phân thuốc / vật tư rồi kéo để xếp thứ tự. Thứ tự lưu ở cột `mix` của ca (`ord` = danh sách id dòng `shift_items`, xem `MixOrder`) nên đồng bộ sang mọi máy; chi tiết ca, nhân bản, ca mẫu, lưu thành công thức đều theo thứ tự này.
  - **Tên ca tự đặt:** Tự ghép từ loại việc + tên phân thuốc/vật tư hoặc số phút tưới (VD: *"Phun lá Lazio Teen CC500EC"*, *"Tưới 20p"*).
  - **Lọc phân thuốc theo loại việc:** Bỏ phân / Tưới phân → chỉ hiện nhóm *Phân bón gốc*; Phun lá / Phun thân cành / Xử lý cây bệnh → chỉ hiện *Thuốc BVTV + Phân bón lá* (có nút *"Hiện tất cả"*).
  - **Phối nhiều công thức:** Chọn nhiều công thức trong 1 ca, mỗi công thức có số lần pha riêng; vật tư trùng nhau tự gộp 1 dòng và tính lại chính xác khi đổi số lần pha (không cộng dồn).
  - **Ca mẫu & Nhân bản:** Lưu ca thành mẫu (`tplName`) và nhân bản từ ca gần đây hoặc từ ca mẫu đã lưu.
  - **Nhắc ca làm hằng ngày:** Thông báo lúc 22:00 mở danh sách cập nhật nhanh trạng thái ca trong ngày, có nút *"Chưa làm hôm nay"* để dời ca.

## 6. Công thức pha (`recipes`)
- Phân loại theo công dụng (phun, bón phân, chế phẩm) và giai đoạn.
- Danh sách vật tư kèm liều lượng pha, lượng nước (`waterL`) và cách pha.
- Hỗ trợ **kéo thả tay nắm** để sắp xếp thứ tự pha thuốc.
- Tự động gợi ý *"Lưu thành công thức"* khi một tổ hợp phân thuốc lặp lại từ 2 ca trở lên, và cho phép tạo công thức trực tiếp từ trang chi tiết ca.