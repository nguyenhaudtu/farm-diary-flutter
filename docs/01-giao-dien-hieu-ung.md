# Giao diện, Hiệu ứng & Bố cục Đa thiết bị

Ảnh tham chiếu trực quan nằm trong `docs/ui-ref/`.

## 1. Hệ màu, Hình khối & Hiệu ứng
- **Chế độ Sáng / Tối / Hệ thống:**
  - **Sáng:** nền `#F6F7F5`, thẻ `#FFFFFF`, chữ chính `#17261B`, chữ phụ `#3A493D`, chữ mờ `#6F7D72`, viền `#E6EBE6`, nền nhẹ `#EEF2EE`, màu nhấn `#1F5A45`, nền nhấn nhạt `#E3F1E7` / `#CFE8D6`.
  - **Tối:** nền `#111513`, thẻ `#1B201D`, chữ chính `#E8EFE9`, chữ mờ `#93A095`, màu nhấn `#2F8A63`, nhấn sáng `#72D1A0`, nền nhấn nhạt `#1E3A2C` / `#2B4C3A`.
  - **Bảng phối màu 5 vai trò (2.22.0, thay 8 màu gốc cũ):** mỗi bảng có **Nhấn** (nút, tab chọn), **Tiêu đề** (chữ chính), **Mô tả** (chữ phụ, icon thường), **Nền thẻ** (nền trang suy ra: Sáng nhạt hơn 60%, Tối sẫm hơn 35%), **Phân cách** (đường kẻ, viền thẻ); bản Sáng và Tối riêng. 8 bảng có sẵn: Vườn xanh (mặc định), Sầu riêng, Bạc hà, Trời biển, Oải hương, Hồng phấn, Đất nung, Đen trắng (`monochrome`) + **Tùy chỉnh** (đổi từng vai trò cho chế độ đang hiển thị, chép từ bảng có sẵn). Code: `AppPalette` / `SchemeRoles` (`lib/core/theme/app_palette.dart`), `AppTheme.schemeOf`; prefs `settings.scheme`, `settings.scheme.light|dark`. Bản cũ lưu `settings.seedColor` tự đổi sang bảng gần nhất (màu tự chọn → Tùy chỉnh với màu Nhấn đó).
- **Hình khối & Viên thuốc:**
  - Thẻ bo góc `20 px`, bóng nhẹ.
  - Thanh tab và nút bấm dạng **viên thuốc**, cao `46 px`.
  - Hiệu ứng kính mờ (**Blur**): điều khiển bằng 1 công tắc duy nhất; khi tắt, mọi thanh và nút nổi dùng nền đặc.
- **Hiệu ứng chuyển động mượt (60/120 Hz):**
  - Vuốt chuyển trang/tab theo kiểu băng chuyền (`PageView` giữ sống `KeepPage`), không dựng lại toàn bộ cây widget khi đang kéo.
  - Viên nền (pill) trượt lò xo mượt theo tab đang chọn; bấm chuyển tab liên tục bỏ qua lần dựng trung gian.
  - Thay đổi cục bộ chỉ cập nhật phần đổi, không làm giật hay thay đổi kích thước thanh điều hướng.

## 2. Khung ứng dụng trên Điện thoại (< 720 px)
- **Header trên cùng:** Logo lá + chữ `Diary` + icon đồng bộ xoay vòng bên cạnh; bên phải là cụm nút tròn công cụ: Nhắc việc, Lịch sử, Cài đặt (2.22.0 bỏ Hoàn tác / Làm lại; Cẩm nang, Công thức chuyển vào Cài đặt › Vườn, bật "Hiện trên thanh công cụ" thì hiện lại — prefs `ui.tools.shown`).
- **Thanh điều hướng nổi ở đáy:** Khung viên thuốc bo `28–30 px`, nền kính mờ có viền nhạt, gồm 4 tab: **Hôm nay · Nhật ký (icon lịch hiện số ngày hôm nay) · Kho · Thống kê** (2.22.0: Thư viện thành tab con của Kho — Phân thuốc / Vật tư / Thư viện; Tiền vào Thống kê — Tiền (Công / Chi phí) / Việc / Tổng chi / Tổng kết; `InventorySub`, `StatsSub`, chuyển tab con bằng `goToSubTab`). Tab đang chọn mở rộng thành viên thuốc nền nhấn có cả icon và chữ; tab khác chỉ hiện icon.
- **Nút `+` tròn nổi (`52 px`, 2.22.0; rail 44–50 px):** Màu nhấn chủ đạo, nằm bên phải thanh điều hướng. Chạm = thêm nhanh theo trang hiện tại; nhấn giữ (~0,45s) = menu mở rộng (Công thức, Chi phí, Trả công, Vật tư, Phân thuốc, Nhân bản ca, Mẫu (thêm ca từ ca mẫu đã lưu), Thêm ca).
- **Vị trí thanh tab phụ (trên / dưới):** Tùy chọn trong Cài đặt. Khi đặt ở dưới, thứ tự từ dưới lên: **Thanh điều hướng → Tab phân loại (`.seg`) → Thanh kỳ Tuần / Tháng / Vụ** (2.19.0: bỏ hàng ◀ ▶; bấm lại nút đang chọn để chọn ngày đầu / vụ — xem `docs/04`). Thanh phụ dạng viên (`PillSegmented`) có `onReselect`: Nhật ký › Tuần / Tháng bấm lại mở lịch chọn ngày đầu.
- **Thư viện — ngày ảnh (2.36.0):** ảnh ca theo **ngày ca**; ảnh phân thuốc / vật tư theo **phiếu nhập** (`PhotoDates.ofItem`): phiếu gần nhất trước hoặc đúng ngày thêm ảnh; không rõ ngày thêm (hoặc thêm trước mọi phiếu) thì phiếu đầu tiên; không có phiếu nhập mới lấy ngày thêm ảnh. `shotDate` năm 2000 là ngày giả bản cũ ghi, coi như không có và không ghi nữa. Thứ tự (`PhotoRules.compare`): ngày → `ts` (ảnh mới ghi `ts` lúc thêm) → tên → tên tệp (số tự nhiên) → id; chỉ ngày và giờ đảo theo Mới/Cũ nhất trước.
- **Web — thanh trạng thái (2.19.0):** `SystemUiOverlayStyle.statusBarColor` trên web thành meta `theme-color` → web dùng `scaffoldBackgroundColor` (trong suốt bị vẽ thành dải đen); `WebThemeColor` đặt lại sau mỗi khung hình; `web/index.html` chỉ còn một thẻ `id="flutterweb-theme"`.
- **Ẩn/hiện thanh khi cuộn:**
  - Cuộn xuống `> 8 px` → ẩn thanh điều hướng & thanh phụ;
  - Ẩn thanh thì trang ngắn lại (`barsReserveProvider`, `_navShrink`). Chỗ đang xem lố quá cuối trang mới không quá 56 px thì ẩn và **giữ nguyên chỗ** (`_hold`); lố nhiều hơn (kéo sát cuối trang) thì **để thanh đứng yên**, không ẩn (2.33.0);
  - Cuộn lên `≥ 70 px` (hoặc kéo nhẹ khi đã ở đỉnh trang) → hiện lại; ở đỉnh trang luôn hiện; bấm "Lên đầu trang" cũng hiện lại.
  - **Trang ngắn không giật (2.32.1, sửa lại ở 2.33.0):** đệm đáy bớt ngay khi thanh bắt đầu ẩn, nội dung đang xem không bị kéo ngược. `_KeepOffsetPhysics` coi `_hold` là cuối trang; tên trang thu lại thì đáy trang dính đáy màn hình. Bấm nút điều hướng để ẩn thì giữ chỗ rồi trượt êm về. Danh sách của trang chính **không dùng `SingleChildScrollView`**, dùng `CustomScrollView` / `ListView`.
  - **Nút tìm kiếm ở cuối trang (2.33.0):** điện thoại, nút Lên đầu trang hiện thì hàng nút nổi đứng ngang bên trái nó, sát đáy (trước đây nằm cao lơ lửng).
  - **Bấm lại nút điều hướng (2.32.1):** đang ở trang nào mà bấm lại nút của trang đó thì ẩn thanh công cụ + thanh chức năng (`barsTapHiddenProvider`, `NavController.tapIndex`), bấm nữa thì hiện. Áp cho **mọi trang**: ẩn ở một trang thì các trang khác cùng ẩn, hiện thì cùng hiện (2.33.0); mở lại app thì hiện. Thanh điều hướng vẫn giữ, cuộn không làm hiện lại. Các thanh đang ẩn do cuộn thì bấm là hiện. Màn lớn: ẩn nút chức năng của trang (công cụ nằm trong cột điều hướng nên giữ nguyên); điện thoại xoay ngang ẩn cả cột công cụ. Mỗi thanh nghe `pageBarShownProvider`.
  - Trong 700 ms sau khi ẩn, bỏ qua cuộn không do ngón tay (`dragDetails == null`) để thanh không bật lại. Các trang chính luôn kéo được (`AlwaysScrollableScrollPhysics`) nên trang vừa đủ màn hình vẫn kéo xuống để hiện thanh.
  - **Hiệu ứng ẩn/hiện (2.22.0):** mọi thanh cùng nhịp `barSlideDuration` 240 ms, mờ dần + trượt (`FadeTransition` + `SlideTransition`/co chiều cao, nội dung trong `RepaintBoundary`); bộ điều khiển chạy tuyến tính, đường cong `easeOutCubic` áp lên giá trị → vuốt nhanh đổi hướng giữa chừng thì quay đầu tại chỗ, không giật. Đệm đáy của trang đổi một lần, khi thanh đã ẩn xong (hiện thì đổi ngay) để trang không xếp lại giữa hiệu ứng.

## 3. Bố cục Màn hình lớn (Web Desktop) & Tablet (iPadOS & Android, ≥ 720 px)
1. **Cụm điều hướng dọc & Đảo vị trí Thanh điều hướng:**
   - Toàn bộ cụm điều hướng gom thành thanh dọc (Navigation Rail) ở cạnh màn hình (720–1099 px dạng gọn 88 px; ≥ 1100 px dạng đầy đủ 220 px).
   - **Thứ tự từ trên xuống bắt buộc:**
     1. **Thanh công cụ** (Nhắc việc, Lịch sử, [Công thức, Cẩm nang nếu bật], Cài đặt);
     2. **Thanh điều hướng 4 tab** (nằm **bên dưới** thanh công cụ);
     3. **Nút Menu / Thêm (`+`)** nằm dưới cùng.
2. **Đổi vị trí Cụm điều hướng Trái ↔ Phải (Thao tác 1 tay):**
   - Cho phép chuyển toàn bộ cụm điều hướng (công cụ + 4 tab + nút `+`; cửa sổ thấp tự thu ô tab còn 44 px để khỏi cuộn) sang **cạnh Trái** hoặc **cạnh Phải** màn hình để thuận tiện cầm tablet bằng 1 tay.
   - Đổi nhanh qua nút chuyển trên thanh công cụ hoặc trong Cài đặt › Giao diện; lưu cục bộ trên từng máy (`ui.navSide`).
3. **Giao diện Master–Detail (vùng nội dung ≥ 900–1000 px):**
   - Chia đôi màn hình: cột **Master** bên trái là danh sách/lưới chính; khung **Detail** bên phải (rộng ~420–480 px, có nút đóng `✕` và phím `Esc`) hiển thị chi tiết ca làm, form thêm/sửa ca, chi tiết mặt hàng kho, công nợ từng người, ảnh lớn hoặc nội dung cài đặt.
   - Mở/đóng khung Detail không làm thay đổi kích thước hay gây co giật thanh điều hướng.
4. **Nhấn giữ chỉnh kích thước ô thông tin (Hôm nay, Thống kê, Kho, Nhật ký):**
   - Nhấn giữ vào thẻ/ô thông tin (~0,5s) để bật chế độ chỉnh lưới (2 cột điện thoại, 4 cột tablet, 6 cột desktop):
     - Đổi kích thước ô theo bội số lưới (`1×1`, `2×1`, `1×2`, `2×2` hoặc kéo tay nắm ở góc);
     - Kéo thả đổi vị trí, ẩn/hiện ô;
     - Tự động sắp xếp kín và căn đều đáy (`packAll`), lưu cấu hình riêng cho từng trang vào máy (`ui.layout.*`).

## 4. Cử chỉ, Nút Back & Form chuẩn
- **Bấm nhãn trạng thái trên ô ca (2.32.0):** mỗi lần bấm chuyển Chưa làm → Đang làm → Đã làm → Chưa làm (`ShiftStatus.next`), lưu ngay, kho trừ / hoàn theo. Ca tương lai không đổi được (báo lý do); nhãn *Quá hạn* vẫn là dời sang hôm nay. Trong 1 giây sau khi đổi chỉ nhận bấm tiếp trên chính ca đó (tránh bấm nhầm ca vừa trượt vào chỗ cũ).
- **Vuốt ô ca:** Vuốt sang **trái** = Nhân bản ca; vuốt sang **phải** = Đổi trạng thái Xong / Chưa làm.
- **Vuốt trên lịch Tháng/Tuần:** Chỉ khối lịch trượt ngang sang tháng/tuần kế bên, không kéo theo cả trang.
- **Thứ tự ưu tiên nút Back:**
  1. Đóng hộp thoại/popup hoặc thoát chế độ chỉnh kích thước ô;
  2. Đóng ô tìm kiếm đang mở;
  3. Đóng khung chi tiết (Detail);
  4. Về tab con đầu tiên của trang hiện tại;
  5. Về tab **Hôm nay**;
  6. Tại **Hôm nay**: báo *"Bấm lần nữa để thoát"*, bấm tiếp trong 2 giây thì thoát ứng dụng.
- **Form & Hộp thoại:** Nhãn nằm phía trên ô nhập full-width; ô ngày bấm mở lịch chọn nhanh; nút Lưu / Hủy / Xóa nổi cố định ở đáy form; popup tự thiết kế tiêu đề `"Farm Diary"`, không dùng hộp thoại hệ thống thô.

## 5. Màn hình Hôm nay & Thư viện ảnh
- **Hôm nay (các khối tùy chỉnh được kích thước & thứ tự):**
  - Lời chào theo buổi + nhiệt độ/lượng mưa + địa điểm;
  - Thẻ **Ngày dương & Âm lịch / Tiết khí** (ô ngày dương lớn bên trái, ngày âm + Can Chi năm/tháng/ngày + tiết khí hiện tại & số ngày tới tiết kế tiếp);
  - **3 ô tóm tắt ngang**: số ca tuần này (bấm mở Thống kê › Việc lọc tuần), tiền chi tuần này (bấm mở Thống kê › Tổng chi lọc tuần), chu kỳ hiện tại;
  - **Mặt trời & mưa hôm nay** (sau 18h tự chuyển ngày hôm sau): bình minh/hoàng hôn, giờ nắng đỉnh + UV, giờ có mưa + lượng mưa + % xác suất;
  - **Ca làm dự kiến**: hiện ca `Đang làm` / `Chưa làm` mọi ngày + ca đã làm hôm nay, kèm nhãn chuỗi `(n ngày - ca thứ k)`; mặc định 3 ca không trùng tên + nút `Xem thêm`;
  - Cảnh báo cách ly thuốc (PHI), lịch tưới theo giai đoạn & mưa, thời tiết tuần, chu kỳ ra hoa & tuổi trái.
- **Thư viện ảnh:**
  - Lọc theo `Tất cả / Phân thuốc / Vật tư / Ca làm` và theo nhãn ảnh; xem theo `Ngày / Tuần / Tháng`, sắp xếp mới/cũ.
  - Lưới ảnh 3 cột bo góc đều nhau, có dải nhãn tên mặt hàng/ca ở cạnh dưới ảnh.
  - Khung xem ảnh gốc toàn màn hình mượt mà, tự tải trước ảnh trước/sau, cho phép tải ảnh về máy hoặc xóa bộ nhớ đệm ảnh đã lưu trên Drive.

- **Tổng quan, chế độ chỉnh (2.29.0):** ba nút cỡ Nhỏ / Vừa / Lớn là biểu tượng khung theo tỉ lệ ô (`_SizeGlyph`), giữ để xem tên.

## 6. Widget màn hình chính (Android, từ 2.20.0)
- Thêm bằng cách giữ tay trên màn hình chính › Tiện ích › Farm Diary. Vẽ bằng giao diện gốc Android (RemoteViews), màu theo Sáng / Tối của máy (`values` / `values-night/widget_colors.xml`), bo góc 24 dp, icon nét mảnh dạng vector (`ic_w_*`), không emoji. Chưa có bản iPadOS/iOS (cần WidgetKit trên Mac).
- **Thống kê tháng** (4×2, kéo giãn được): tiêu đề "Tháng m/yyyy" + giờ cập nhật; 4 ô Chi phí, Tiền công, Còn nợ (đỏ khi còn nợ), Ca đã làm trong tháng này. Chi phí theo cách tính đang chọn ở Thống kê (Đã mua / Đã dùng). Bấm mở trang Thống kê.
- **Thêm nhanh** (4×1): 3 nút Thêm ca / Phân thuốc / Vật tư, mở thẳng form tương ứng (giống nút +).
- **Hôm nay** (4×3, kéo cao được): icon thời tiết (nắng / mây / mưa), thứ và ngày, mưa (mm, %) và nhiệt độ; dòng "n ca · còn k chưa xong"; tối đa 6 ca trong ngày (Đang làm → Chưa làm → Đã làm), mỗi ca hiện tên, loại việc · lô và trạng thái màu; quá 6 ca hiện "+n ca khác". Bấm một ca mở chi tiết ca, bấm phần còn lại mở Hôm nay.
- Bấm widget mở app theo đường dẫn `farmdiary://widget/...` (`add/shift|drug|supply`, `stats`, `today`, `shift?id=`); app đóng các bảng đang mở rồi thực hiện lệnh.
- **Kính / Phẳng (2.29.0):** nền widget theo Cài đặt › Giao diện của app (`HomeWidgetRules.look` → khóa `w.glass`, `w.glassAlpha`; `WidgetKit.style`). Phẳng: nền đặc như cũ. Kính: nền trong suốt theo thanh Độ trong suốt (đậm tối thiểu 40%), viền và ô bắt sáng. Android không cho widget làm mờ hình nền phía sau.
- **Co giãn theo cỡ (2.32.0):** kéo widget to / nhỏ là vẽ lại với cỡ chữ, khung và mức chi tiết vừa chỗ (`FitWidgetProvider` vẽ riêng từng cỡ, `Box` tính tỉ lệ; tỉ lệ 1 ứng với rộng 300dp, tối đa 1.7). Cỡ chữ gốc lớn hơn trước (14–24).
  - Hôm nay: ưu tiên hiện đủ ca → thêm chi tiết → chữ to. Mức 1 tên + trạng thái, mức 2 thêm loại việc · lô, mức 3 thêm phân thuốc, vật tư theo thứ tự pha. Luôn có tiết khí đang diễn ra; đủ chỗ thì thêm âm lịch và tiết kế tiếp. Tối đa 8 ca, thiếu chỗ thì gom "+n ca khác".
  - Thống kê: thấp nhất chỉ Chi phí, Tiền công; cao hơn đủ 4 ô, rồi dòng phụ (tháng trước, số công, số người, ca chưa xong), rồi cơ cấu chi phí có thanh tỉ trọng.
  - Thêm nhanh: biểu tượng và chữ lớn theo nút.

## 7. Ủng hộ tác giả (từ 2.21.0)
- Lần mở app đầu tiên mỗi ngày (kể cả quay lại app sang ngày mới) mở bảng **Ủng hộ Farm Diary**: lời cảm ơn, ảnh mã QR, ngân hàng · chủ tài khoản, nút **Lưu mã QR** (bảng chia sẻ / lưu ảnh), **Để sau** và **Tôi đã ủng hộ**. Bấm Tôi đã ủng hộ → không nhắc nữa (`ui.donate.done`, chỉ lưu trên máy; không kiểm tra được giao dịch). Các lần mở sau trong ngày không nhắc (`ui.donate.day`).
- Bảng chờ 5 giây sau khi mở và chờ tới khi không còn hộp thoại / form nào khác đang mở (Có gì mới, Cập nhật…).
- Thông tin lấy từ `assets/donates/donate.json` (`bank`, `holder`, `account` tùy chọn để hiện nút Chép, `qr`). Cài đặt › Ứng dụng › **Ủng hộ tác giả** mở lại bảng bất cứ lúc nào.

## 6. Tổng quan (thay trang Hôm nay, 2.24.0)
- Tab đầu tiên đổi tên **Tổng quan** (`AppTab.today` giữ nguyên mã). Trang `lib/ui/pages/overview/overview_page.dart`; widget ở `overview_widgets.dart`, thành phần vẽ chung ở `overview_kit.dart`; bố cục + kỳ ở `lib/state/layout/overview_layout.dart`.
- 9 widget: Lịch hôm nay, Thời tiết, Chi phí, Ca dự kiến, Ca làm, Chu kỳ & tuổi trái, Kho, Công & nợ, Thu hoạch & lãi. Chỉ số dùng chung công thức với trang chi tiết (`CostStats`, `LaborLedger`, `SeasonSummary`, `statsCostFactsProvider`).
- 3 cỡ: Nhỏ 160 · Vừa 184 · Lớn 340 px cao (`ovHeight`). Hai widget Nhỏ liền nhau ghép một hàng (`ovPack`).
- Màn lớn (`Breakpoints.isWide`): mọi màn hình gộp thành một trang cuộn dọc, trải kín bề ngang; 3 cột khi vùng trang từ 1000 px, 2 cột từ 600 px (`ovColumns`). Mỗi widget chiếm một cột, Nhỏ cao bằng Vừa, Lớn bằng hai hàng. Kéo thả vẫn lưu theo màn của điện thoại.
- **Lướt tiếp, chấm vị trí (2.36.0):** ở trang cuối kéo tiếp thì sang Nhật ký (`_onPages` giao phần kéo dư cho `PageView` chính; theo cài đặt vuốt chuyển trang). Chấm vị trí mờ đi sau khi dừng 1 giây, lướt thì hiện lại; đang chỉnh sửa thì luôn hiện.
- **Kỳ (2.28.0):** không còn thanh Kỳ chung. Mỗi widget có số liệu theo kỳ (Chi phí, Ca làm, Công & nợ, Thu hoạch) tự chọn Tuần, Tháng, Năm, Vụ, Tất cả, năm nút liền trong một khung (`OvPills`, `ovPeriodsProvider`), mặc định Tháng, nhớ trên máy (`ui.overview.periods`).
- **Bấm widget mở đúng kỳ (2.33.0):** Chi phí, Công & nợ, Thu hoạch mở Thống kê, Ca làm mở Nhật ký › Ca làm (bật đủ trạng thái cho khớp số ca) ở kỳ widget đang chọn; màn lớn mở khung chi tiết đúng kỳ. Năm và Tất cả (`MoneyPeriodKind.year`, `all`) chỉ hiện nút ở thanh kỳ khi đang xem.
- **Nội dung lấp đầy widget (2.33.0):** không dùng `Spacer` cho phần trống: `_fill` hiện thêm biểu đồ khi đủ cao, danh sách tự tính số dòng theo chiều cao, vòng tròn to theo ô, ô cao ở màn lớn phóng nội dung tối đa 1,4 lần (`_wideContent`).
- **Màn lớn (2.28.0):** lưới (`ovGrid`, `ovRowHeight`) cao đúng bằng thanh điều hướng, ô cuối mỗi cột giãn cho kín đáy; thiếu chỗ thì thu nhỏ nội dung, quá nhiều hàng thì cuộn. Chạm widget mở khung thứ ba (`_openWide`: Chi phí, Ca làm, Ca dự kiến dùng khung có sẵn; còn lại là `OverviewDetail`); điện thoại vẫn sang trang. Khi chỉnh sửa, màn ngang hiện Thêm widget và Xong trên thanh điều hướng (`_WithEditPill`, `ovEditHandlersProvider`), bấm Xong thì ẩn; màn dọc và điện thoại là một hàng ở đầu trang.
- **Khung màn lớn (2.28.0):** không có tiêu đề trang; nút trạng thái đồng bộ (`SyncDot`) ghim đầu thanh điều hướng. Màn đặt dọc: cột nút chức năng nằm ngay trên thanh điều hướng (`railStripsProvider`, `_PageStrip`), không chiếm cột riêng. Màn đặt ngang: nút chức năng nằm trong thanh điều hướng, mỗi nút có tên (`_RailBody`, `StripAction.label`), thứ tự: đồng bộ, công cụ, nút chức năng, 4 tab, nút Thêm. Phần điều hướng (4 tab, đổi cạnh, nút Thêm) chiếm 45–60% chiều cao; nút chức năng ở giữa, cần thêm chỗ thì lấn lên công cụ (mất tên, rồi thu vào nút ba chấm trên đầu thanh). Các phần giãn ra, thu lại có hiệu ứng.
- **Nút nổi góc dưới (2.28.0, chỉ màn lớn đặt ngang, `Breakpoints.floatTools`):** màn lớn đặt dọc và điện thoại vẫn dùng thanh chức năng (`filter` / `filterActions` của `FunctionBarLayout`), riêng Tìm kiếm của Kho nổi ở mọi màn. `FloatArea` đặt hàng nút (`FloatRow`, `FloatButton`, `FloatSegments`, `FloatGroup`) cùng cạnh thanh điều hướng, tự xuống hàng khi hẹp và tự cộng chiều cao vào đệm đáy của nội dung. Kho: Tìm kiếm, Thẻ / Bảng, Xem & xếp. Thư viện: Tất cả / Phân thuốc / Vật tư / Ca làm, Ngày / Tuần / Tháng, Nhãn và bộ nhớ ảnh, thứ tự. Nhật ký › Tuần: cập nhật ca, đảo ngày, ẩn ngày trống; Ca làm: trạng thái và kỳ. Thống kê: kỳ (Tiền thêm Công / Chi phí, màn lớn thêm Trả công).
  - **Hàng nút tự ẩn (2.30.0):** ở màn rộng, `FloatArea` tự có nút *Lên đầu trang* (`float-top`) chung hàng, luôn chừa sẵn chỗ. Cả hàng ẩn khi cuộn xuống, hiện lại khi cuộn lên hoặc tới cuối trang; đệm đáy đủ để dòng cuối nằm trọn phía trên hàng nút. Tổng quan không có `FloatArea` nên vẫn dùng nút của `AppShell`; điện thoại giữ như cũ.
- **Thanh điều hướng khi trang không có nút chức năng (2.28.0):** không để trống ở giữa, công cụ và các tab giãn đều cho kín thanh.
- **Ô đang chọn (2.28.0):** dùng `outlinedCardShape` (viền 1.2, bo góc lấy từ `cardTheme`), không tự đặt bo góc riêng vì sẽ bị cắt góc.
- Chỉnh sửa: bấm giữ widget (hoặc nút ở góc phải) vào chế độ chỉnh, kéo luôn trong một lần chạm; nút trừ ẩn, 3 nút Nhỏ/Vừa/Lớn đổi cỡ, "Thêm widget", "Thêm màn hình". **Xong** mới lưu; thoát cách khác (đổi tab, Back) trả về bố cục cũ. Kéo sát mép trái/phải 0,6 giây để chuyển widget sang màn khác.
- Bố cục lưu ở khóa cục bộ `ui.overview.layout` (không đồng bộ).

## 7. Kính / Phẳng và lịch chọn ngày
- **Cài đặt › Giao diện › Kiểu giao diện:** Kính (mặc định) hoặc Phẳng (như bản 2.24). Kính có 4 thanh chỉnh: Độ trong suốt, Độ mờ nền, Ánh sáng nền, Đổ bóng (0–100%, 0 = không bóng; áp cho widget, thẻ và mọi `GlassPill`: thanh điều hướng, chức năng, công cụ, nút +; popup giữ bóng riêng); dùng chung cho thẻ, thanh điều hướng, popup. Nút + ở kiểu Kính là `GlassPill` nhuộm màu nhấn, kiểu Phẳng là khối màu nhấn đặc (2.29.0). Kéo chỉ đổi hình minh họa, thả tay mới áp dụng cả app. Khóa cục bộ `ui.glass*`; bản web mặc định độ mờ 0 (blur khi cuộn gây giật).
- **Thông số đi theo theme:** `GlassStyle.of(context)` (`lib/core/theme/glass_style.dart`). Viền và bóng nổi khối: `GlassBorder`. Khối nổi: `GlassPanel` (`lamp: true` = vạch sáng cạnh trên, chỉ dùng cho lịch); mọi thanh nổi, thanh công cụ và nút chức năng: `GlassPill` (`lib/ui/widgets/glass.dart`). Màu luôn lấy từ bảng màu giao diện.
- **Nút chọn (2.30.0):** mọi nút chọn dùng chung `ChoiceStyle` (`lib/core/theme/choice_style.dart`). Kính = viên kính trong, mép trên bắt sáng, không bóng, ô chọn nhuộm màu nhấn; Phẳng = các nút nằm chung một rãnh chìm, ô chọn là miếng sáng chữ màu nhấn. Chip đặt trong `ChipGroup` (tự xuống hàng) hoặc `ChoiceTray` (một hàng; `bar: true` khi nằm đè lên nội dung cuộn); chọn một trong vài mục dùng `ChoiceBar`, không dùng `SegmentedButton`; ô tự vẽ dùng `ChoicePlate`.
- **Ô ca làm (2.30.1):** `ShiftTile` dùng `ChoiceStyle.tile`, nhãn trạng thái (`StatusChip`) dùng `ChoiceStyle.badge`, đầu trang Tuần / Tháng dùng `ChoicePlate`, cùng chất liệu với nút chọn.
- **Hàng nút bấm (2.31.0):** `ActionRow` (Nhập / Xuất / Kiểm kê ở chi tiết kho) cùng chất liệu với nút chọn; Phẳng là các miếng nổi trên rãnh.
- **Góc widget màn hình chính (2.31.0):** bo 28dp (`w_radius`, mức tối đa Android cho phép) và báo `clipToOutline` để One UI không cắt mất viền ở góc.
- **Popup:** dùng `showAppDialog` / `showAppSheet` (`app_popups.dart`), không gọi thẳng `showDialog` / `showModalBottomSheet` (sẽ mất lớp mờ phía sau).
- **Thẻ cần cắt góc:** dùng `ClippedCard`, không đặt `clipBehavior` trên `Card` (cắt mất bóng đổ).
- **Trang mở bằng `MaterialPageRoute`:** bọc `AppBackdrop`, vì Scaffold trong suốt ở giao diện Kính.
- **Chọn ngày:** `showAppDatePicker` hoặc nhúng `AppCalendar` (`app_date_picker.dart`), không dùng hộp chọn ngày Material.

## 7. Màn hình khởi động (2.36.0)
- `lib/ui/shell/splash.dart`: `SplashHost` phủ lên app lúc mở mới, chạy 1 giây: logo nổi lên → trượt sang trái, tên ứng dụng trượt từ dưới logo sang phải → mờ vào app. App chỉ dựng khi logo và tên đã đứng yên (`SplashView.settled`), mỗi khung hình tiến tối đa 34 ms: máy chậm vẫn thấy đủ chuyển động. Máy tắt hiệu ứng thì vào thẳng app. Logo theo Cài đặt, nền theo `AppTheme.page`. Logo và tên có bóng đổ 2 lớp (`SplashView.shadows`).
- Màn hình chờ của Android (`launch_background`, `values-v31`) chỉ có nền trơn cùng màu nền mặc định, không vẽ logo để logo không hiện hai lần.
