# Kho Phân thuốc, Vật tư & Chấm công làm việc

## 1. Quản lý Kho (`items` & `stock_moves`)
- **Hai phân mục chính:** `Phân thuốc` (nhóm: *Phân bón gốc*, *Phân bón lá*, *Thuốc BVTV*…) và `Vật tư`.
- **Dòng tổng quan đầu trang:** Hiển thị ngắn gọn trên 1 hàng, VD: `Kho phân thuốc · 16 mặt hàng · Tồn kho 6,2tr đ`.
- **Hai chế độ hiển thị:**
  - **Dạng Thẻ (mặc định):** Gom theo từng nhóm thành thẻ bo góc có tiêu đề nhóm + số lượng `(n)`. Mỗi mặt hàng hiển thị 2 dòng với **chấm tròn màu trạng thái** bên trái:
    - Chấm xanh lá: Còn hàng (`qty > minStock`);
    - Chấm đỏ: Sắp hết (`0 < qty <= minStock`);
    - Chấm xám: Đã hết (`qty <= 0`).
    - Dòng 2: `<tồn> <đơn vị> · <ngày nhập gần nhất dd/mm>`.
  - **Dạng Bảng:** Các cột Tên, Tồn, Đơn vị, Giá bình quân, Giá trị tồn, Nhập cuối (bấm tiêu đề cột để sắp xếp).
- **Lọc, Sắp xếp & Tìm kiếm:**
  - Lọc theo `Tất cả / Còn / Sắp hết / Đã hết` kèm số lượng từng loại.
  - Tìm kiếm hỗ trợ gõ tiếng Việt không dấu (nút kính lúp nổi phía trên cụm điều hướng dưới).

## 2. Quy tắc Tính tồn kho & Giá vốn bình quân gia quyền
Tồn kho và giá vốn được tính lại tuần tự từ toàn bộ lịch sử `stock_moves` chưa bị xóa mềm, sắp theo `date` rồi theo `updatedAt`:
1. **Nhập kho (`nhap`):**
   - `avg = (qty <= 0) ? unitCost : (qty * avg + q * unitCost) / (qty + q)`
   - `qty += q`
   - Cập nhật `lastInDate` và lưu **Giá nhập gần nhất** (thay cho nhãn "Đơn giá" cũ).
2. **Xuất kho (`xuat`):**
   - `qty -= q`
   - `unitCost` của phiếu xuất ghi nhận đúng bằng giá bình quân gia quyền tại thời điểm xuất.
3. **Kiểm kê / Điều chỉnh (`dieu_chinh`):**
   - `qty += q`, với `q = tồn thực tế − tồn sổ sách`.

## 3. Liên kết Ca làm ↔ Kho & Dự kiến dùng
- **Tự động xuất kho theo ca:** Khi ca chuyển sang `Đang làm` hoặc `Đã làm` (và `dedOn = true`), mỗi dòng `shift_items` sinh ra một phiếu xuất `stock_moves` với:
  - `id = 'sm_' + shift_item.id`
  - `type = 'xuat'`
  - `source = shiftId`
- **Hoàn kho:** Khi ca chuyển về `Chưa làm` hoặc bị xóa, hệ thống **xóa mềm** các phiếu xuất `sm_*` tương ứng để hoàn lại tồn kho.
- **Kiểm soát vượt tồn:** Trong form ca làm, không cho phép nhập số lượng vật tư vượt quá tồn kho khả dụng; xuất kho thủ công vượt tồn phải hiển thị hộp thoại xác nhận.
- **Lượng dự kiến dùng:** Tổng số lượng mặt hàng nằm trong các ca còn ở trạng thái `Chưa làm` (bỏ ca chỉ dùng phần còn lại, không pha thêm — 2.15.2) (hiển thị trong chi tiết mặt hàng để chủ vườn chủ động nhập thêm).

## 4. Chi tiết mặt hàng, Thao tác & Quản lý ảnh
- **Thông tin mặt hàng:** Tên, nhóm, đơn vị tính, giá nhập gần nhất, tồn tối thiểu (`minStock`), số ngày cách ly (`phiDays` — 2.19.0 bỏ ô nhập trong form, giá trị cũ vẫn giữ), thành phần, công dụng, **Liều lượng** (`doseQty`) + **Đơn vị sử dụng** (`doseUnit`), lượng nước (`waterL`), cách dùng (`methods`), bộ ảnh đính kèm.
- **Lịch sử mặt hàng:** Danh sách các lần nhập/xuất/kiểm kê trên 1 hàng gọn (`dd/mm/yy · số lượng · tiền`); bấm vào dòng xuất theo ca mở thẳng trang chi tiết ca đó.
- **Menu thao tác (nút menu tròn nổi góc dưới phải):** `Nhập kho`, `Xuất kho`, `Kiểm kê`, `Sửa`, `Gộp mặt hàng`, `Xóa`, `Đóng` (mọi thao tác đều ghi lịch sử để Hoàn tác được).
- **Gợi ý tên trùng:** Khi thêm mới hoặc sửa tên mặt hàng, nếu tên gần giống mặt hàng đã có (bỏ qua dấu, hoa/thường), hiển thị cảnh báo kèm nút mở mặt hàng cũ hoặc gộp.
- **Ảnh mặt hàng & Ca làm:**
  - Chụp từ camera hoặc chọn nhiều ảnh từ máy.
  - **Chọn ảnh ngay trong form (2.15.0):** form Thêm/Sửa phân thuốc – vật tư có 2 nút `Thêm ảnh` / `Chụp ảnh` ở đầu form; form Thêm/Sửa ca có mục `Hình ảnh` dưới Ghi chú (sửa ca: bỏ được ảnh cũ). Dải ảnh nhỏ: chạm đổi nhãn, `X` bỏ ảnh. Ảnh nén + lưu trên máy ngay khi chọn; hủy form thì xóa dữ liệu ảnh chưa gắn (`ImageRepository.discard`). Thêm mặt hàng: ảnh lưu cùng bước Hoàn tác tạo mặt hàng; ca dài ngày: ảnh chỉ gắn ca đầu chuỗi.
  - Nén ảnh phía client: cạnh dài tối đa `1280 px`, chất lượng JPEG `0.78` (nếu dung lượng vẫn `> 400 KB` thì nén lại ở `0.65`), kèm ảnh thu nhỏ `320 px` chất lượng `0.7`.
  - Gắn nhãn ảnh (`Mặt trước`, `Mặt sau`, `Thành phần`, `Bệnh - sâu hại`, `Hóa đơn` hoặc nhãn tùy chỉnh quản lý trong Cài đặt).
  - Đặt tên file chuẩn theo tên mặt hàng hoặc tên ca kèm nhãn và ngày.

## 5. Công làm việc (`labor`)
- Ghi nhận trong từng ca làm: tên người làm, đầu việc (`task`), kiểu công (`kind`: công ngày, công giờ, khoán…), số lượng (`units`), đơn giá (`unitPrice`), thành tiền (`amount = units * unitPrice`), ghi chú.
- **Ghi nhớ thông minh:** Hệ thống tự ghi nhớ danh sách người làm đã từng nhập kèm kiểu công và đơn giá gần nhất để tự điền nhanh ở các ca sau.
- **Giá vốn ca làm:** `Tổng chi phí ca = Tổng tiền vật tư/phân thuốc (shift_items.amount) + Tổng tiền công (labor.amount)`.