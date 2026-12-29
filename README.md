# Farm Diary – Nhật ký nông nghiệp

Sổ nhật ký vườn điện tử **miễn phí, mã nguồn mở**, làm cho bà con trồng sầu riêng (và cây ăn trái nói chung). App chạy **offline** trên điện thoại, máy tính bảng và trình duyệt; dữ liệu đồng bộ vào **Google Sheets / Google Drive của chính bạn**.

> *English summary:* Farm Diary is a free, open-source, offline-first farm journal (built for durian orchards in Vietnam). Data stays on your device and syncs to **your own** Google Sheet via Apps Script — there is no third-party server. Vietnamese and English UI. License: GPL-3.0.

## Ảnh chụp màn hình

**Điện thoại**

<p>
  <img src="docs/screenshots/phone-nhat-ky.jpg" width="19%" alt="Nhật ký theo tháng">
  <img src="docs/screenshots/phone-kho.jpg" width="19%" alt="Kho phân thuốc">
  <img src="docs/screenshots/phone-thong-ke.jpg" width="19%" alt="Thống kê chi phí">
  <img src="docs/screenshots/phone-thu-vien.jpg" width="19%" alt="Thư viện ảnh">
  <img src="docs/screenshots/phone-cai-dat.jpg" width="19%" alt="Cài đặt">
</p>

**Máy tính / máy tính bảng (giao diện tối)**

<p>
  <img src="docs/screenshots/desktop-hom-nay.png" width="49%" alt="Hôm nay">
  <img src="docs/screenshots/desktop-nhat-ky.png" width="49%" alt="Lịch nhật ký">
  <img src="docs/screenshots/desktop-cam-nang.png" width="49%" alt="Cẩm nang">
  <img src="docs/screenshots/desktop-ky-niem.png" width="49%" alt="Kỷ niệm">
</p>

## Tính năng

- **Hôm nay:** thời tiết theo tọa độ vườn, ca cần làm, nhắc việc, thống kê nhanh.
- **Nhật ký:** ca làm theo tuần / tháng / vụ; ca nhiều ngày, công thức pha, chu kỳ ra hoa – đậu trái, trạng thái Chưa làm / Đang làm / Đã làm.
- **Kho:** phân thuốc và vật tư, nhập – xuất – tồn theo giá bình quân gia quyền, cảnh báo sắp hết.
- **Tiền:** tiền công từng người, trả công, còn nợ, chi phí khác.
- **Thống kê & tổng kết:** chi phí theo kỳ, so với kỳ trước, tổng kết vụ, thu hoạch theo hạng, xuất dữ liệu ra Markdown, Excel và PDF ảnh.
- **Thư viện ảnh** của ca làm và mặt hàng.
- **Widget màn hình chính (Android):** thống kê tháng, thêm nhanh, thời tiết + ca hôm nay.
- Giao diện Sáng / Tối, điện thoại – máy tính bảng – máy tính, tiếng Việt / English.

## Cài đặt

| Thiết bị | Cách cài |
| --- | --- |
| **Android** | Tải file `farmdiary-<số>.apk` ở mục [**Releases**](../../releases/latest), mở file để cài (cho phép "Cài ứng dụng không rõ nguồn gốc"). App tự báo khi có bản mới. |
| **iPhone / iPad / máy tính** | Mở bản web [farmdiary.pages.dev](https://farmdiary.pages.dev); trên iPhone/iPad bấm *Chia sẻ › Thêm vào MH chính*. |

Mỗi file APK trong Releases có kèm mã **SHA-256** để bạn kiểm tra file tải về đúng là bản do dự án phát hành.

## Kết nối Google Sheets (không bắt buộc)

App dùng được ngay không cần mạng. Muốn sao lưu và dùng chung trên nhiều máy, bạn tự tạo một Apps Script **trong tài khoản Google của bạn** (khoảng 5 phút):

1. Trong app: *Cài đặt › Kết nối › Hướng dẫn kết nối*, bấm **Sao chép mã**.
2. Làm theo từng bước trong app (tạo dự án Apps Script, dán mã, triển khai Ứng dụng web).
3. Dán URL và Mã khóa vào app.

Mã Apps Script nằm sẵn ở [`assets/apps_script/Code.gs`](assets/apps_script/Code.gs) — bạn đọc được toàn bộ trước khi dùng.

## Quyền riêng tư

- **Không có máy chủ của dự án.** Không thu thập, không quảng cáo, không theo dõi.
- Dữ liệu nằm trên máy của bạn; nếu bật đồng bộ thì đi thẳng vào Google Sheet / Drive **của bạn**.
- App chỉ kết nối thêm tới [Open-Meteo](https://open-meteo.com) (thời tiết, chỉ gửi tọa độ vườn khi bạn đã nhập) và GitHub (kiểm tra bản mới).

## Build từ mã nguồn

Cần Flutter 3.50 trở lên.

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run
```

- Kiểm tra: `flutter analyze` và `flutter test`.
- Build APK phát hành cần khóa ký riêng: chép `android/key.properties.example` thành `android/key.properties` và điền thông tin khóa của bạn (file này **không** được đưa lên git).
- Tài liệu kỹ thuật: [`docs/`](docs/) (kiến trúc ở [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)).

## Góp ý & báo lỗi

- Báo lỗi / đề xuất tính năng: mục [**Issues**](../../issues).
- Muốn đóng góp mã: xem [CONTRIBUTING.md](CONTRIBUTING.md).
- Lỗ hổng bảo mật: xem [SECURITY.md](SECURITY.md).

## Ủng hộ tác giả

Farm Diary miễn phí. Nếu app giúp ích cho vườn của bạn, bạn có thể ủng hộ một ly cà phê qua chuyển khoản **Techcombank – Nguyễn Bá Hậu**. Mã QR có trong app (*Cài đặt › Ủng hộ tác giả*) và tại [`assets/donates/`](assets/donates/). Cảm ơn bạn!

## Giấy phép

[GNU GPL v3.0](LICENSE) — bạn được dùng, sửa và phát hành lại; bản sửa đổi khi phát hành cũng phải công khai mã nguồn theo GPL-3.0.
