# Farm Diary – Tính năng hiện tại (bản web 126 · APK 1.0.1 · Code12.gs)

Bản gọn để tối ưu tiếp. Lịch sử chi tiết từng bản: `nhat-ky-pwa126\Nhat-ky-cap-nhat.md`.

## Nền tảng
- PWA chạy web (Cloudflare `farm-diary.pages.dev`) + app Android (Capacitor, repo `nguyenhaudtu/farm-diary-app`, tự cập nhật theo web). Offline-first (IndexedDB), đồng bộ Google Sheets/Drive qua Apps Script, thời tiết Open-Meteo.
- Thanh điều hướng 5 tab: **Hôm nay · Nhật ký · Kho · Thư viện · Tiền**; header: Hoàn tác, Làm lại, Lịch sử, Công thức, Cẩm nang, Cài đặt. Nút **+** (chạm = thêm nhanh theo trang, giữ = menu: Công thức, Chi phí, Trả công, Vật tư, Phân thuốc, Nhân bản ca, Thêm ca).
- Màn lớn: cột trái (điều hướng + công cụ + nút Thêm), khối tự xếp cột đều, bằng đáy.
- Cử chỉ: vuốt chuyển trang/tab, trượt viên nền thanh điều hướng, vuốt ô ca (trái Nhân bản, phải Xong/Chưa làm), kéo xuống hiện thanh chi tiết. Back: đóng cửa sổ → Back 2 lần về Hôm nay → hỏi Thoát (app: thoát thật).

## Hôm nay
Khối tùy chỉnh (bật/tắt, kéo thả): lời chào + thời tiết, âm lịch & tiết khí, mặt trời & mưa, **Ca làm dự kiến** (ca Chưa làm/Đang làm mọi ngày, 3 ca không trùng tên, Xem thêm), Ghi nhanh (Tưới, Phun lá, Bỏ phân, Như ca trước), tóm tắt tuần, cảnh báo cách ly thuốc, lịch tưới (theo giai đoạn, mưa), thời tiết tuần, chu kỳ ra hoa & tuổi trái, kho cần chú ý, cẩm nang 7 ngày tới.

## Nhật ký
- Tab **Tuần / Tháng / Ca làm / Thống kê**. Lịch tháng cố định 6 hàng, chọn nhanh tháng/tuần; ô ca trong ngày cùng cỡ (Đang làm → Chưa làm → Đã làm → Kết thúc sớm).
- **Ca làm**: lô, ảnh (nén, gắn nhãn), ngày, giai đoạn (Phục hồi, Tích trữ, Nuôi bông, Nuôi trái, Vào cơm, Thu hoạch – tự đề xuất), 14 loại việc, phút tưới, nhắc lại việc, phân thuốc (lọc theo loại việc, phối nhiều công thức) / vật tư (không vượt tồn), công (người, việc, kiểu công, đơn giá), ghi chú, thời tiết. Tên ca tự đặt.
- **Trạng thái**: Chưa làm (chưa trừ kho) · Đang làm (trừ kho) · Đã làm · Kết thúc sớm. Ca tương lai luôn Chưa làm; 23h: Đang làm → Đã làm, Chưa làm dời sang ngày sau.
- **Ca dài ngày**: chọn số ngày → chuỗi ca từng ngày; ca sau có "Dùng phân thuốc còn lại" / "Pha thêm"; sửa 1 ca hỏi áp dụng cho các ca sau; Kết thúc sớm.
- Nhân bản ca, lưu ca mẫu, tạo công thức từ ca. Nhắc ca làm hằng ngày (thông báo + danh sách cập nhật trạng thái).
- Thống kê công việc: thời gian tưới, biểu đồ phút tưới, số lần làm theo loại.

## Kho (Phân thuốc / Vật tư)
- Danh sách hoặc bảng theo nhóm; lọc Còn/Sắp hết/Đã hết, sắp xếp, tìm kiếm. Tồn kho bình quân gia quyền.
- Mặt hàng: ảnh, nhóm, đơn vị, giá, thành phần, công dụng, liều pha, cách dùng; chi tiết lịch sử nhập/xuất/kiểm kê, dự kiến dùng. Menu: Nhập kho, Xuất kho, Sửa, Gộp, Xóa. Gợi ý tên trùng.

## Thư viện
Ảnh theo tháng/nhãn/mặt hàng, xem ảnh gốc (lưu máy hoặc online), tải ảnh về.

## Tiền
- **Công**: theo tuần/tháng/vụ/tùy chọn, theo tên hoặc theo việc; công – trả – còn; Trả công chọn ngày công, trả nợ.
- **Chi phí** khác (Điện, Xăng, Dầu, Sửa chữa, Thuế đất, Lãi vay, Khác) theo loại/ngày.
- **Thống kê**: Tiền chi (chi phí, chi khác, công, bình quân/cây, chi phí gộp, so sánh cùng kỳ, biểu đồ 12 tháng cột/tròn); Tổng kết mùa (sản lượng, hạng A/B/C/Dạt/Kem, đợt thu hoạch, lợi nhuận); xuất CSV.

## Khác
- **Công thức** pha (phun, phân, chế phẩm), thứ tự pha kéo thả. **Cẩm nang** theo giai đoạn. **Lịch sử** thao tác + Hoàn tác/Làm lại.
- **Cài đặt** – Ứng dụng: giao diện (Hệ thống/Sáng/Tối, 19 màu + tùy chỉnh, Blur, nền theo màu), thanh chức năng trên/dưới, cử chỉ, thanh chi tiết, nhắc ca. Kết nối: Google, thời tiết, nhãn ảnh, ảnh tải về, sao lưu & chuyển dữ liệu. Vườn: lô, vị trí, số cây theo tuổi, ngưỡng tuổi trái, nhắc tưới, vụ mùa, xuất CSV. Tìm kiếm trong cài đặt.

## Còn tồn / ý tưởng tối ưu
- Viết lại vuốt chuyển trang kiểu cuộn ngang gốc (nếu còn giật); thông báo native trong app; tải file (CSV, ảnh) trong app Android.
- Audit cũ: bỏ `remindAfterDays` và thời tiết nhập tay trong ca; "Đơn giá" → "Giá nhập gần nhất"; thu hoạch tự đánh số đợt + điền giá; nhớ người làm kèm giá/kiểu công; gộp nguồn kiến thức (Cẩm nang / Gợi ý giai đoạn / Công thức).
- Chia sẻ / Google Play: chế độ nhiều người dùng (mỗi người một Drive), AAB, chính sách quyền riêng tư (để sau).
