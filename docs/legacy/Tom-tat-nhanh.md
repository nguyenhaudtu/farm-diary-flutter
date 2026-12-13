# TÓM TẮT NHANH — "Nhật ký nông nghiệp" (bản 101, SW cache nknn-v103, 26/11/2026)
Đọc file này trước; chi tiết từng bản ở `trang-thai-du-an.md` và `Nhat-ky-cap-nhat.md`.

## 1. Tổng quan
- PWA thuần JS (không framework), offline-first, IndexedDB `nknn` (get/all/put/save/remove/getSet). Đồng bộ Google Apps Script → Sheets + Drive (ảnh nén, sao lưu) + Open-Meteo. Web + APK (PWABuilder/TWA, Samsung S24 Ultra) + iOS web + màn lớn ~1920×955.
- Script: ico, app, fmt, kho, ca, home, guide, stats, info, backup, recipes, gallery, money, nav (theme.js ở head). Style: nhiều khối `<style>` nối cuối index.html (khối sau đè khối trước).
- Mỗi bản: tăng `APP_V` (app.js) + cache `nknn-vN` (sw.js) → copy `pwa` → `nhat-ky-pwaN` + zip PHẲNG → ghi "## Bản N" vào Nhat-ky-cap-nhat.md → commit về `D:\Download\Vide_Code\Nhatkynongnghiep` → deploy Cloudflare Pages `farm-diary` (farm-diary.pages.dev) → cập nhật project doc. Sau deploy: đóng/mở lại app, xem Cài đặt › Kết nối ghi đúng số bản.
- Test: Playwright, `python3 -m http.server 8765` trong /home/claude/pwa, serviceWorkers:'block', chờ ≥5 s; điện thoại 412×860 isMobile, màn lớn 1280×800; chế độ tab dưới: `window._tbb=true; localStorage.nknn_tbpos='bottom'; tbSync()`. Điều hướng: `navTo('pt'|'cong'|'settings'…)`.

## 2. Trang & tính năng
- **Hôm nay (info)**: lời chào + thời tiết, ca dự kiến/đang làm, ghi nhanh, âm lịch, nắng/mưa, kho cần chú ý; tùy chỉnh khối.
- **Nhật ký (home)**: Tuần / Tháng / Ca làm (+ Thống kê công `hmode='stat'`); lịch tháng, ca nhiều ngày (endDate), ca dự kiến (chưa trừ kho) ↔ đã làm, Đang làm, dời ca; thông tin ca (`openShift`); form ca (lô, ảnh, ngày, giai đoạn, loại việc, thuốc/vật tư, công, công thức).
- **Kho**: Phân thuốc / Vật tư; lọc, sắp xếp, thẻ/bảng; tồn kho bình quân gia quyền; xuất kho tự trừ theo ca; chi tiết mặt hàng (Nhập/Xuất/Sửa/Gộp/Xóa qua nút menu tròn `.imenu`); tìm kiếm.
- **Thư viện (gallery)**: ảnh theo ngày/tuần/tháng, nhãn ảnh, khung xem.
- **Công thức (recipes)**: pha nhiều thuốc, gợi ý từ ca.
- **Tiền (cong)**: Công (theo tên/việc, trả công, nợ), Chi phí (theo loại/ngày), Thống kê (Tiền chi / Tổng kết mùa: chi gộp, thu hoạch hạng A/B/C/Dạt/Kem, vụ mùa).
- **Cài đặt** 3 tab: Cài đặt app (giao diện, vị trí thanh tab, vuốt chuyển trang, nhắc ca hằng ngày) · Kết nối (Google, thời tiết, Nhãn hình ảnh, Hình ảnh tải về [tải tất cả/30/15 ngày/theo vụ], sao lưu) · Cài đặt vườn (lô, vị trí, số cây, tuổi trái, nhắc tưới, Vụ mùa, Xuất thống kê CSV chọn mục). Màn lớn: danh sách + khung bên cạnh (master/detail).

## 3. Giao diện — quy ước quan trọng
- Mọi thanh đầu trang gom vào `.tbrow` (`wideFix()` nav.js); viên thuốc cao 46px; thứ tự tab dưới (dưới→trên): Điều hướng → Phân loại → Thời gian. Thanh thời gian `.mbar.u7` (7:3) dùng chung Tuần/Tháng/Vụ/Tùy chỉnh (money.js `lbBars`, `lbRange`).
- Màn lớn = `isWide()` (≥720 × ≥521): cột trái tools + nút +; modal ≥1000px là khung phải dưới `.tbrow` (--mtop), phủ lên không co trang; `scrollbar-gutter:stable`.
- Tìm kiếm điện thoại: nav.js IIFE (srch-h ẩn nav/+ ngay, srch khi bàn phím đổi cỡ, FLIP); mọi input trong #view ẩn thanh khi gõ; kho.js `qToggle/qCollapse`: ô nhập nổi phía trên thanh (tbb) có nút x (`qclear`), Enter giữ từ khóa + bàn phím, đóng bàn phím → xóa & thu; autocomplete tắt toàn app.
- Ẩn thanh khi cuộn (app.js): xuống >8px là ẩn ngay; lên ≥70px (+0,28 s) mới hiện; cuối/đầu trang luôn hiện.
- Modal: `floatActs` đặt nút Lưu/Hủy nổi; `.act.fl` 4 nút chia đều.
- Quy tắc người dùng: một hàng/nowrap, icon SVG (ico.js), form nhãn trên ô full-width, ô ngày bấm mở lịch, tiền có dấu nghìn, Playwright trước khi phát hành, mọi chỉnh sửa áp cho cả màn lớn + điện thoại.

## 4. Chưa xác nhận trên máy thật / việc còn mở
- Mượt của tìm kiếm khi bàn phím thật (Samsung), Back đóng bàn phím, autocomplete Samsung có còn hiện gợi ý.
- Tải hình từ Drive (`imgDownload`) chưa thử với ảnh thật; nút x tìm kiếm trên màn lớn; thanh tab chế độ "ở trên" với ô tìm kiếm.
- farm-diary.pages.dev không mở được từ trình duyệt của Claude → xác nhận bản bằng Cài đặt › Kết nối.
- Chưa làm: vuốt thao tác thẻ ca, bottom sheet Kho, lưới ngang cho Kho/Thư viện, bỏ remindAfterDays, gộp nguồn kiến thức kỹ thuật (xem status doc).
