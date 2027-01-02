# Cài đặt, Đồng bộ Backend & Tiện ích Hệ thống

## 1. Cấu trúc Màn hình Cài đặt (3 Tab)
- Trên điện thoại: bấm một mục thì mở trang riêng (`SettingsEntryPage`), không xổ ra tại chỗ; màn rộng hiện nội dung ở khung bên phải.
- Trên màn hình lớn / Tablet (≥ 900 px): giao diện **Master–Detail** (danh mục bên trái, nội dung cài đặt chi tiết bên phải).
- Kiểu Kính: danh mục chỉ còn chữ trên nền, mục đang chọn tô màu nhạt (`_EntryFrame`); kiểu Phẳng giữ thẻ như cũ.
- **Tìm kiếm & Tùy chỉnh:** Thanh tìm kiếm ngay trong Cài đặt lọc không phân biệt dấu và tự mở mục khớp; cho phép ẩn/hiện và đổi thứ tự các mục cài đặt trên từng tab.

### Tab 1: Cài đặt app
- **Giao diện:** Chế độ `Hệ thống / Sáng / Tối`, bảng 8 màu (7 pastel + Đen trắng) + chọn màu tùy chỉnh, công tắc bật/tắt hiệu ứng `Blur`. Bản web: `Blur` mặc định **tắt** (`!kIsWeb`, 2.16.1) — `BackdropFilter` trên CanvasKit làm cuộn khựng, nhất là Safari iOS.
- **Web trên iOS (lưu ra màn hình chính, 2.16.1):** `web/index.html` dùng `viewport-fit=cover` + `apple-mobile-web-app-status-bar-style = black-translucent` → app vẽ tràn dưới thanh trạng thái, `SafeArea` / `MediaQuery.padding.top` chừa chỗ; nền `html/body` theo Sáng/Tối; `theme-color` (2.19.0) là một thẻ `flutterweb-theme` do app đặt theo giao diện app (không theo hệ thống) — hết dải đen trên thanh trạng thái (xem `docs/01`). Khung nhìn iOS thấp hơn màn hình đúng bằng thanh trạng thái: script `ios-full` báo đủ `clientHeight` và ép `html`, `body` cao bằng màn hình (`!important`, vì Flutter gắn thẳng `position: fixed; bottom: 0; overflow: hidden` lên `body`), không thì đáy app bị cắt. Phải xóa và thêm lại biểu tượng để iOS đọc lại meta. Renderer vẫn CanvasKit: Flutter 3.50 chưa cho WebKit dùng bản WebAssembly (cần Safari ≥ 26.2 và phải tự bật `wasmAllowList`).
- **Điều hướng & Cử chỉ:**
  - Vị trí thanh tab phụ trên điện thoại (`Ở dưới / Ở trên`);
  - Đổi vị trí Cụm điều hướng trên Tablet/Web (`Trái / Phải`) để thao tác 1 tay;
  - Bật/tắt ẩn thanh khi cuộn, vuốt chuyển trang, vuốt ô ca.
  - **Ẩn tên trang & thanh công cụ khi cuộn** (điện thoại, `ui.hideHeader`, mặc định bật — 2.16.0): cuộn xuống thu luôn dòng tên trang + các nút công cụ trên cùng (`BarCollapse` cùng nhịp với thanh tab), cuộn lên / về đầu trang thì hiện lại.
- **Nhắc ca làm hằng ngày:** Bật/tắt + chọn giờ nhắc (mặc định `22:00`), nút *"Xem ca hôm nay"* và *"Gửi thử thông báo"*.
- **Bấm thông báo mở đúng trang (2.32.0):** thông báo mang đường dẫn `AppLink` (payload). Nhắc hằng ngày và thông báo thử mở bảng *Cập nhật ca hôm nay*; nhắc từng ca, nhắc lại mở chi tiết ca đó. Chạy cả khi app đang tắt (`NotificationPort.launchLink`) và đang mở (`taps`); `HomeWidgetHost` xử lý chung với lệnh từ widget.
- **Kênh nhắc từng ca (Chưa làm / Đang làm):** `Thông báo app / Google Calendar / Cả hai` (khóa `settings.remindChannel`, đồng bộ lên Sheet). Thông báo app: 7h sáng ngày của ca, tự hủy khi ca xong / xóa / đổi ngày. Google Calendar: Apps Script (`syncReminderEvent_`) tạo sự kiện 6:30 cho nhắc `ke_hoach`; kênh `app` thì không tạo và xóa sự kiện cũ. Đổi kênh gọi action `resyncCalendar`.

### Tab 2: Kết nối
- **Google Sheets / Apps Script:** Nhập URL Web App (`Code12.gs`) và Mã khóa (`key`), trạng thái đồng bộ gần nhất. 6 nút, 2 hàng × 3 (2.14.1):
  - Hàng 1: `Lưu & đồng bộ` (nổi bật, Filled), `Thử kết nối`, `Kiểm tra đồng bộ` (tonal).
  - Hàng 2: `Tải lại toàn bộ`, `Ghi đè Sheet bằng máy này` (đỏ), `Ngắt kết nối & xóa máy này` (đỏ).
  - Mọi nút trừ Lưu / Thử / Kiểm tra đều hỏi xác nhận, liệt kê từng kết quả. Nút đỏ: tiêu đề + nút xác nhận đỏ; phải tích ô "Tôi hiểu…" (Ghi đè: chỉ khi có dòng sẽ bị đánh dấu xóa, kèm số dòng theo bảng).
  - `Ngắt kết nối & xóa máy này` (`BackupService.wipeAll`): xóa mọi bảng, ảnh, outbox, `sys.sync.*`; chỉ giữ `ui.*`. Báo trước số thay đổi chưa đẩy sẽ mất. Không đụng Sheet / Drive / máy khác.
- **Các máy đã kết nối (2.15.0, Apps Script ≥ 1.16.0):** mỗi lần `pull` máy gửi kèm `device {id, name, platform, app}` (`sys.device.id` / `sys.device.name`, chỉ trên máy); Apps Script lưu danh sách ở Script Properties `DEVICES` (tối đa 40 máy, ghi lại khi đổi thông tin hoặc quá 5 phút).
  - Danh sách: tên, nền tảng, phiên bản app, lần đồng bộ gần nhất; nhãn "Máy này"; nút `Làm mới`, `Đổi tên máy`.
  - Menu từng máy khác: `Xóa dữ liệu máy này` (đỏ, hộp xác nhận liệt kê hậu quả + ô "Tôi hiểu…") → action `wipeDevice {id, on}`; `Hủy lệnh xóa`; `Bỏ khỏi danh sách` (`forgetDevice`, không xóa dữ liệu máy đó).
  - Máy có cờ `wipe`: ở lần đồng bộ kế tiếp `pull` trả `device.wipe = true` → máy đã đẩy hết hàng đợi ở bước 1, dừng đồng bộ, gọi `forgetDevice` chính nó rồi `BackupService.wipeAll()` (như nút Ngắt kết nối), lưu `ui.sync.remoteWipedAt` để báo lại.
  - Máy mất / đã gỡ app thì lệnh không chạy được → đổi mã khóa Apps Script.
- **Thời tiết:** Cấu hình lấy dữ liệu Open-Meteo tự động theo tọa độ vườn.
- **Hình ảnh & Bộ nhớ đệm:**
  - Quản lý danh sách **Nhãn hình ảnh** (thêm/xóa nhãn);
  - Chế độ **Hình ảnh trên máy**: `Lưu hình về máy` (mặc định) hoặc `Xem online`;
  - Công cụ **Tải ảnh về máy** từ Drive (Tải tất cả / 30 ngày / 15 ngày / theo vụ, tải song song 3 ảnh, cho phép dừng giữa chừng);
  - Hiển thị số lượng ảnh + dung lượng cache và nút *"Xóa bộ nhớ đệm ảnh"* (chỉ xóa ảnh đã xác nhận có trên Drive).
- **Sao lưu & Phục hồi:** Xuất/nhập bản sao lưu toàn bộ dữ liệu cục bộ dạng JSON. Phục hồi xóa `sys.sync.cursor` → lần đồng bộ sau tải lại toàn bộ Sheet. Có thêm **Xuất / Nhập cài đặt** (file JSON `farm-diary-settings`: prefs `ui.*` + bảng `settings`, bỏ `sys.*`). Kênh nhắc, bật/tắt và giờ nhắc ngày (`remindChannel`, `remind.dayOn`, `remind.dayAt`) đồng bộ giữa các máy; đổi kênh sẽ ping kiểm tra Apps Script >= 1.14.0.
- **Cập nhật ứng dụng (OTA):** Kiểm tra phiên bản mới và tải cài đặt trực tiếp.

### Tab 3: Cài đặt vườn
- **Lô / Khu vực (`plots`):** Thêm, sửa, xóa tên lô, diện tích (`ha`), số cây, ghi chú. **Sơ đồ hàng (2.22.0):** cột `treeRows` (JSON `[{"n": số cây, "y": năm trồng?}]`, đồng bộ lên Sheet — Apps Script ≥ 1.17.0, cũ hơn thì báo trong kết quả đồng bộ). Tạo nhanh "số hàng × cây/hàng + năm trồng", sửa/xóa từng hàng; có hàng thì số cây của lô = tổng các hàng và "Số cây theo tuổi" tính theo năm trồng từng hàng (hàng chưa rõ năm = cây kinh doanh); lô không có hàng giữ cách nhập cũ (nhóm theo năm trồng).
- **Vị trí vườn:** Tọa độ GPS (vĩ độ, kinh độ) phục vụ dự báo thời tiết và giờ nắng/mưa chính xác. Nút **Mở Google Maps** (2.22.0): có tọa độ thì ghim đúng chỗ, chưa có thì tìm theo tên nơi / mở bản đồ để lấy tọa độ (`mapsUrl`).
- **Số lượng cây theo tuổi:** Phân loại số cây kinh doanh / cây tơ để tính chi phí bình quân/cây.
- **Chu kỳ ra hoa & Ngưỡng tuổi trái (`cycles`):** Khai báo ngày làm bông (`bloomStartDate`), ngày xổ nhụy (`pollinationDate`), mốc thu hoạch dự kiến (105–120 ngày).
- **Nhắc tưới (2.35.0: số phút, giai đoạn, bật / tắt):** mỗi giai đoạn có *số ngày* và *số phút*, để trống thì dùng số gợi ý (phút: theo ca tưới gần nhất, chưa có thì 30). *Giai đoạn hiện tại*: Tự động hoặc tự chọn. Công tắc *Hiện dòng nhắc tưới*. Đồng bộ giữa các máy (`garden.water*`).
- **Vụ mùa (`seasons`):** Danh sách vụ mùa, tạo vụ mới, sửa ngày bắt đầu/kết thúc vụ.
- **Xuất dữ liệu (2.35.0):** xuất từng mục (ca làm, phân thuốc, chi phí và công) của một kỳ ra file PDF kèm ảnh, xem `docs/04-chi-phi-thong-ke.md` mục 4.

## 2. Cơ chế Đồng bộ Google Sheets & Drive (`Code12.gs`)
- **Giao thức:** Gửi `POST` JSON dạng `text/plain` `{key, action, ...}` tới URL Apps Script. Client Dart **bắt buộc tự xử lý HTTP `302` redirect** bằng cách `GET` theo header `location`.
- **Các action chính:** `ping`, `pull {since}`, `push {ops: [{table, record}]}`, `uploadImage`, `getImage`.
- **Quy trình `sync()` 4 bước chạy nền (không chặn giao diện):**
  1. Đẩy hàng đợi `outbox` lên server theo lô tối đa `200` bản ghi; các bản `stale` server trả về (mới hơn trên server) ghi đè ngược về máy;
  2. Gọi `pull` từ mốc `cursor` (`syncedAt > cursor`), cập nhật các bản ghi có `updatedAt` server ≥ máy vào SQLite (bảo vệ các trường cục bộ `keepLoc` nếu server chưa có cột);
  3. Lưu `cursor` mới — **chỉ khi mọi dòng đều ghi được**; có dòng lỗi thì giữ mốc cũ để lần sau tải lại (hàng cùng `updatedAt` với máy thì bỏ qua, không ghi lại);
  4. Đẩy hàng đợi ảnh `imgq` lên Google Drive, nhận `fileId` và `thumbId` cập nhật lại vào bản ghi `items` hoặc `shifts` tương ứng.
- **Chấm trạng thái & kéo để đồng bộ:** chấm cạnh tiêu đề Hôm nay (đỏ chưa đồng bộ / vàng đang đồng bộ / xanh hoàn tất / xám chưa kết nối, chạm = đồng bộ ngay); kéo trang Hôm nay xuống rồi thả = đồng bộ lại (RefreshIndicator, vòng tròn tiến trình).
- **Không nuốt lỗi (2.14.0):** `SyncReport.problems` gom dòng Sheet từ chối (`rejected`), dòng ghi xuống máy lỗi (`SyncCodec.failures`) và cảnh báo Apps Script < 1.15.0 (chưa có cột `shifts.status`). Có lỗi → chấm đỏ, thông báo nêu lý do.
- **Kiểm tra đồng bộ (Cài đặt › Kết nối):** đồng bộ rồi tải toàn bộ Sheet (`pull since 0`), so từng dòng với máy (bỏ mốc thời gian, chuẩn hóa rỗng/[]/số/bool) — chỉ đọc. Lệch → hướng dẫn: máy chính dùng *Dùng dữ liệu máy này làm bản gốc*, máy phụ *Tải lại toàn bộ*.
- **Apps Script 1.15.0:** thêm cột `status` cho `shifts`; `ensureSchema_()` tự thêm cột mới (theo `SCHEMA_VERSION`); `pull` trả `version`.
- **Dòng Sheet thiếu ô bắt buộc (2.15.1 → 2.16.2):** hàng mới tải về (máy chưa có) thiếu cột bắt buộc không có mặc định: nếu `deleted` → bỏ qua, không lưu (không có gì để xóa); còn dùng → số / bool trống = `0`, ngày trống = ngày của `updatedAt`. Chỉ cột chữ bắt buộc (tên, mặt hàng…) trống mới báo lỗi. Trước đây 18 dòng `stock_moves` trống làm đồng bộ báo đỏ và **giữ mốc cũ → mỗi phút tải + ghi lại toàn bộ (~1.400 dòng)**, rất nặng trên web.
- **Web không tự tải ảnh (2.16.2):** `autoDownload = 0` khi `kIsWeb` — giải mã base64 + ghi ảnh gốc vào SQLite trình duyệt làm giật và mở chậm; tải tay ở Cài đặt › Hình ảnh.
- **Apps Script 1.16.0:** danh sách máy (`listDevices`, `wipeDevice`, `forgetDevice`; `pull` nhận `device`, trả `device.wipe`).
- **Chỉ bản mới nhất được đồng bộ và ghi (Apps Script ≥ 1.19.0, 2.37.0):**
  - App gửi `build` (`kBuildNumber` trong `lib/core/app_build.dart`, **phải tăng cùng pubspec khi phát hành**, có kiểm thử so khớp) ở mọi lần gọi; bản chạy thử (không phải release) gửi thêm `dev: true`, không bị chặn và không nâng mức.
  - Apps Script (`gate_`) nhớ số bản cao nhất ở Script Property `MIN_BUILD`; máy thấp hơn hoặc không gửi `build` (≤ 2.36.1, bản PWA cũ) bị từ chối mọi action trừ `ping, listDevices, wipeDevice, forgetDevice, appUpdate`, mã lỗi `OLD_APP`. Lệnh xóa từ xa vẫn tới được máy bản cũ. Bản mới có lỗi: chạy tay `allowOldApps()` để tắt chặn, `blockOldApps()` để bật lại.
  - Trong app: `appLockProvider` khóa khi Apps Script từ chối (`sys.lock.serverBuild`) hoặc khi kiểm tra cập nhật thấy bản mới (`sys.lock.releaseBuild`), nhớ trong SharedPreferences nên mất mạng vẫn khóa. `AppDatabase.writeGuard` chặn `DbWrites.run`, cài đặt đồng bộ và phục hồi sao lưu; khóa `ui.*` / `sys.*` vẫn ghi được. Hàng đợi chưa đẩy được giữ, tự gửi sau khi cập nhật.
  - Giao diện: dải trên cùng *Bản cũ, chỉ xem được* + nút *Cập nhật* (Android mở cửa sổ tải, web tải lại trang); nút Lưu của form thành *Cập nhật để lưu*.
  - Thứ tự phát hành: GitHub (APK) → web → bản đầu tiên kết nối sẽ tự bật chặn.
- **Apps Script 1.18.0 (2.37.0):** thêm cột `labor.paidBy`, `payments.debt` để máy khác thấy công đã trả. Lần đầu gặp script ≥ 1.18.0 mỗi máy đẩy cờ sẵn có lên một lần (`sys.sync.paidSynced`); trước đó ô trống trên Sheet không xóa cờ trên máy. Ảnh gửi lại không tạo tệp trùng. `cleanupSheet()` (chạy tay trong trình soạn): sao lưu rồi xóa dòng rỗng, cắt ô thừa cuối tab; dòng đã xóa còn nội dung được giữ.
- **Chống lặp / mất dữ liệu (2.37.0):** sửa ca giữ nguyên mã dòng công (không xóa rồi tạo lại), công đã trả không đổi tiền được từ form ca; dòng Sheet từ chối ở lại hàng đợi, lần sau gửi lại; bản cũ server trả về không đè bản vừa sửa; đẩy / tải ảnh đọc lại danh sách ảnh trước khi ghi, một ảnh lỗi không chặn ảnh khác; cẩm nang mẫu dùng mã cố định `sg_app_NN`.
- **Gộp ghi (2.37.0):** mỗi trang tải về ghi trong một giao dịch. Đo 940 dòng trên máy tính: 2,9 giây → 0,35 giây, số lần truy vấn tính lại 2.360 → 6.
- **Tự động kích hoạt đồng bộ:** Khi mở app, khi quay lại app từ nền (`resumed`), sau khi lưu dữ liệu (debounce) và định kỳ mỗi 1 phút khi app đang mở và có mạng (chốt ngày 23h chạy sau khi đã đồng bộ).

## 3. Thời tiết, Âm lịch & Cập nhật OTA Android
- **Thời tiết (Open-Meteo):** Lấy nhiệt độ hiện tại, dự báo 7 ngày, giờ bình minh/hoàng hôn, giờ nắng đỉnh điểm + chỉ số UV, khung giờ có mưa + lượng mưa (mm) + xác suất (%). Lưu cache cục bộ 30–45 phút để dùng khi mất mạng. **Nhiều mô hình (2.22.0):** gọi `models=ecmwf_ifs025,gfs_seamless,icon_seamless,gem_seamless,jma_seamless`; nhiệt độ, UV lấy trung vị; mưa (giờ / ngày) chỉ tính khi đa số mô hình cùng báo (5 mô hình: 3; 3–4: 2), lượng mưa = trung vị các mô hình báo mưa; xác suất = trung vị cột xác suất, thiếu thì = tỉ lệ mô hình báo mưa. Lỗi thì gọi lại mô hình mặc định (`OpenMeteoParser`).
- **Âm lịch & Tiết khí:** Tính toán cục bộ trên máy theo thuật toán Hồ Ngọc Đức (múi giờ `+7`), không cần mạng: ngày/tháng âm lịch, Can Chi năm/tháng/ngày, ngày mùng 1/rằm, tiết khí hiện tại và đếm ngược số ngày tới tiết khí kế tiếp.
- **Cập nhật OTA trên Android (`ota_update`):**
  - Sau khi khởi động 3 giây hỏi **GitHub Releases** (`api.github.com/repos/nguyenhaudtu/farm-diary-flutter/releases/latest`, APK đính kèm tên `farmdiary-<build>.apk`, ghi chú = nội dung release) và, nếu đã cấu hình Apps Script, thư mục APK trên Drive (`appUpdate`). Chọn bản có `build` cao nhất; một nguồn lỗi thì bỏ qua (2.21.0);
  - Khi có `build` cao hơn bản đang cài, hiển thị hộp thoại thông báo thay đổi → tải file APK có thanh tiến trình → gọi trình cài đặt gói của Android (`REQUEST_INSTALL_PACKAGES` + `OtaUpdateFileProvider`) để cài đè giữ nguyên toàn bộ dữ liệu cục bộ.
- **Cập nhật widget màn hình chính (Android, `home_widget`):**
  - App đang mở: khi ca, công, trả công, chi phí, khoản chi, thời tiết hoặc ngôn ngữ đổi → gom 2 giây rồi ghi khóa `w.*` (chuỗi đã định dạng) và vẽ lại 3 widget; khi thoát ra màn hình chính / quay lại app thì cập nhật ngay.
  - App tắt: tác vụ nền `widgetRefresh` (workmanager, khoảng mỗi giờ) tải lại thời tiết khi cache quá hạn và vườn đã có tọa độ, rồi ghi lại số liệu; tác vụ chốt sổ 23h cũng làm mới widget. Tác vụ nền chỉ đọc, không sửa dữ liệu đồng bộ (ngoài `weather_daily` như khi mở app).
