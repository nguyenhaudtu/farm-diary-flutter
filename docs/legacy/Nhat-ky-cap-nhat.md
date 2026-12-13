# Nhật ký cập nhật - Nhật ký nông nghiệp (Diary)

## Bản 11 - 23/11/2026 (nhat-ky-pwa11.zip) - ĐÃ DEPLOY Cloudflare Pages (farm-diary)
Code.gs: không đổi (vẫn Code6.gs / v1.6.0), không cần dán lại Apps Script.
- Back: Back ở Lịch sử/cửa sổ chỉ đóng cửa sổ; về trang gốc hỏi "Thoát ứng dụng?" (Ở lại/Thoát), Back thêm vẫn hỏi lại.
- Nút "Tùy chỉnh trang" gộp vào menu "+" (chỉ hiện ở Thông tin, Nhật ký, Thống kê).
- Màn hình lớn (>=1000px): chia khung song song, chi tiết mở ở khung phải; Nhật ký: lịch trái, danh sách ngày phải.
- Trạng thái đồng bộ thành icon cạnh chữ Diary (chạm để xem chi tiết và đồng bộ lại).
- Phân thuốc/Vật tư: thanh công cụ một dòng (🔍, Lọc, Sắp xếp, Hiển thị), bỏ tiêu đề + nút Thêm.
- Bỏ nút Kiểm kê trong chi tiết mặt hàng.
- Ca ở tương lai tự thành "Việc cần làm" (📌 Ca dự kiến); việc nhắc lại kèm "↺ Ca trước" (ngày, tên ca, vật tư đã dùng).
- Lịch tháng: ô co giãn theo số việc trong ngày (tối đa hiện 3 việc, kèm "+N việc").
- Service worker cache: nknn-v13. Icon riêng đã thay (icon-192/512, maskable-192/512).

## Bản 10 - 23/11/2026 (nhat-ky-pwa10.zip, Code6.gs v1.6.0)
- Lưu dạng xem Danh sách/Bảng; Thống kê vào thanh dưới (3 tab: Chi phí, Công việc, Tổng kết mùa), mỗi tab tùy chỉnh khối riêng.
- Nút Lịch sử thao tác; địa chỉ vườn ở trang Thông tin; sắp xếp thanh dưới bằng nhấn giữ + kéo (rung kiểu iOS).
- Nút "+" gộp (Thêm ca, Phân thuốc, Vật tư, Công thức); icon Nhật ký hiện ngày hôm nay; Nhật ký tùy chỉnh khối.
- Form ca: tách "Thêm lô" và "Chu kỳ ra hoa"; sửa nội dung Việc chưa hoàn thành.
- Trang Công thức (pha thuốc/phân/chế phẩm), gắn vào ca và đối chiếu. Backend thêm bảng recipes.

## Bản 12 (23/11/2026) — nhat-ky-pwa12 + Code7.gs (v1.7.0)
- Chọn nhiều ảnh + nút Chụp; gắn nhãn ảnh (Mặt trước/Mặt sau/Thành phần/Bệnh-sâu hại); ảnh lưu thời điểm chụp.
- Trang Thư viện (Gallery) thay "Ca làm" trên thanh dưới: lọc Phân thuốc/Vật tư/Ca làm, nhãn; gom theo ngày chụp; mở ảnh lớn + sang mục/ca gốc.
- Ca làm chuyển vào Nhật ký (chế độ thứ 4 "Ca làm"); thêm xem theo Vụ mùa (Xem + Nhóm).
- Trang Công 3 tab: Công | Tạm ứng (ứng/trả, còn nợ từng người, Chốt công tuần/tháng, xuất CSV, in) | Chi phí khác (điện, xăng dầu, sửa chữa, thuế đất, lãi vay, khác).
- Thống kê: thêm "Chi phí khác" vào tổng chi, so sánh, xuất CSV.
- Backend: thêm bảng payments, expenses (đã dán Apps Script, chạy setup, deploy phiên bản 8). SW cache nknn-v14. Đã deploy Cloudflare.
- Còn lại: Đợt B (Công thức gọn + lịch sử pha, Nhân bản/ca mẫu), Đợt C (thiết kế lại giao diện).

## Bản 13 (23/11/2026) — nhat-ky-pwa13 (Code.gs không đổi, vẫn Code7)
- Nhật ký/Ca làm: Ngày|Tuần|Tháng|Ca làm + Xem + Nhóm cùng một hàng; hàng kế: tháng ◀▶ và "n ca · Tổng chi"; nhóm tuần ghi "Tuần này / Tuần trước", từ tuần thứ 3 mới ghi ngày; thẻ ca gọn (lưới nhiều cột trên màn hình rộng).
- Thư viện: ảnh Phân thuốc/Vật tư xếp theo ngày nhập hàng đầu tiên, ảnh ca theo ngày ca; tiêu đề ngày riêng một dòng, ảnh xếp lưới đều; bấm ảnh hiện ngay thông tin + lịch sử nhập/dùng (không cần bấm "Mở mục này").
- Kho Phân thuốc/Vật tư: mỗi nhóm một tiêu đề riêng + lưới thẻ đều; thống nhất kiểu nút (cao, bo góc, cỡ chữ). SW cache nknn-v15.

## Bản 14 (23/11/2026) — nhat-ky-pwa14 + Code8.gs (v1.8.0) — Đợt B
- Công thức: thanh công cụ gọn như Kho (🔍, lọc loại, sắp xếp), thẻ gọn gom theo loại; "Gợi ý từ ca làm" chạm để xem lịch sử pha (từng ca, lượng từng vật tư) với link mở thẳng ca làm; nút Lưu thành công thức.
- Ca mẫu: nút ⭐ Lưu làm mẫu / Bỏ ca mẫu trong chi tiết ca; nút Nhân bản (và mục ⧉ Nhân bản ca trong nút ＋) mở 2 lựa chọn: Từ ca gần đây | Từ ca mẫu đã lưu, chọn ngày rồi Tiếp tục. Ca mẫu hiện dấu ⭐ trong danh sách.
- Backend: shifts thêm cột tplName (Apps Script đã dán, chạy setup, deploy phiên bản 10). SW cache nknn-v16. Đã deploy Cloudflare.

## Bản 15 (Đợt C – Bước 1: giao diện mới)
- Hệ màu sáng/tối theo thiết bị, thẻ bo tròn, nút viên thuốc, icon SVG mới (ico.js).
- Thanh điều hướng 5 tab: Hôm nay | Nhật ký | Kho (Phân thuốc/Vật tư) | Thư viện | Tiền (Công, Tạm ứng, Chi phí, Thống kê).
- Trang Hôm nay: lời chào + thời tiết, việc nổi bật với nút Xong, Ghi nhanh (Tưới/Phun thuốc/Bón gốc/Như ca trước), 3 ô tóm tắt tuần.
- Không đổi Code.gs (vẫn Code8.gs).

## Bản 16 (Đợt C – chỉnh sau Bước 1)
- Thanh dưới chế độ tối: nền sáng hơn, viền + bóng nhẹ, không còn chìm vào nền.
- Thanh dưới không còn giật xuống khi vào Thư viện (chỉ ẩn/hiện khi người dùng thật sự cuộn, tắt scroll-anchoring).
- Hôm nay: bấm "ca tuần này" → Nhật ký/Ca làm; bấm "tiền chi tuần này" → Tiền/Thống kê/Tiền chi (đổi tên tab "Chi phí" thành "Tiền chi", gồm phân thuốc, vật tư, công).
- Nhật ký/Tuần: "Tuần này", "Tuần trước", sau đó chỉ ghi ngày–ngày/năm, chữ nhỏ gọn một hàng.
- Tiền/Tạm ứng: mỗi người = Tên + 4 số to (Công, Ứng, Trả, Còn/Ứng dư); bỏ dòng số lặp.
- Thư viện: nút lọc dạng viên thuốc mới (icon + số lượng), tự xuống hàng gọn.
- Tải ảnh nhanh hơn: chỉ tải ảnh sắp hiện, 6 ảnh song song, bộ nhớ đệm trong phiên, hiện mờ dần.
- Không đổi Code.gs.

## Bản 17
- Tạm ứng: số Công/Ứng/Trả/Còn nhỏ lại để không bị cắt trên điện thoại; bỏ số tiền lặp ở dòng lịch sử.
- Thư viện: thanh chia loại dùng cùng kiểu với các trang khác (Tất cả / Phân thuốc / Vật tư / Ca làm), bỏ số đếm và icon.

## Bản 18 (đồng nhất hiển thị, không ngắt dòng)
- Chi tiết vật tư: nút Nhập/Xuất/Sửa/Gộp/Xóa xếp lưới gọn 2 hàng; lịch sử nhập/xuất một hàng (ngày dd/mm/yy, tên ca rút gọn "…", số tiền không ngắt dòng); nhãn rút gọn.
- Thanh chia trang (Tuần này/Tuần qua/Tháng này/Tháng qua/Tùy chọn, các tab Thống kê…) luôn vừa khít chiều ngang, không còn phải kéo ngang; kiểu `.tabs` giống `.seg`.
- Chốt công & bảng lương: mỗi người một thẻ (Công/Ứng/Trả/Nợ đầu + Còn trả), thay bảng rộng; nút xếp lưới.
- Tiêu đề "Thống kê chi phí" → "Tiền chi".

## Bản 19
- Sửa các ô nhập không có type (form Ghi tạm ứng/trả lương, Chốt công tùy chọn) bị lệch, tràn màn hình: nay nhãn nằm trên, ô nhập đủ rộng, cùng kiểu mọi form.
- Nút bấm cao hơn (≥44px); Lưu/Hủy/Xóa xếp lưới đều; nút +Ứng/+Trả to hơn.
- Lịch sử vật tư: bỏ tên ca; bấm cả hàng để mở ca; hàng gọn (ngày dd/mm/yy · số lượng · tiền · ✕).
- Lịch sử tạm ứng một dòng, ghi chú dài rút gọn "…".
- Số trong thẻ Chốt công không còn bị cắt "…".

## Bản 20 (Đợt C – Bước 2: Kho, Nhật ký/Ca làm, Thư viện)
- Kho: thẻ ảnh lớn 64px bo tròn, tên + nhãn trạng thái màu (Còn/Sắp hết/Hết), tồn và giá trị tồn rút gọn (400k đ); ô ảnh trống đổi màu theo trạng thái; thanh công cụ vừa một hàng (đổi "Danh sách" → "Thẻ"); thanh Phân thuốc/Vật tư to hơn.
- Nhật ký/Ca làm: thẻ ca 2 dòng có icon theo loại việc (tưới, phun thuốc, bón...), tổng chi rút gọn; bỏ dòng chi tiết thuốc/vật tư/công và ghi chú (xem trong ca).
- Thay emoji bằng icon SVG ở các thẻ Kho, Ca, Thư viện, dòng việc/nhắc ở Nhật ký.
- Thư viện: ảnh bo tròn, nhãn gọn.

## Bản 21 (Đợt C – sửa lô 1 trước Bước 3)
- Ghi chú ca làm nổi bật: dải vàng có icon ở thẻ ca (1 dòng, cắt "…") và khung "GHI CHÚ" lớn ở đầu chi tiết ca; chỉ hiện khi có ghi chú.
- Tab Ca làm đồng bộ 3 tab Ngày/Tuần/Tháng: thanh tab → chọn tháng ◀ ▶ (giữa) → Xem/Nhóm (giữa) → tổng.
- Xem ảnh Thư viện: khung ảnh + khung thông tin cố định kích thước cho mọi ảnh (cuộn bên trong), hàng ◀ Đóng ▶ mỏng 36px.
- Nút Đóng chuyển lên góc phải trên (✕) ở chi tiết phân thuốc/vật tư và chi tiết ca.
- Nút "Thêm" thành nút tròn + ở cuối thanh điều hướng; thanh điều hướng gọn: tab không chọn chỉ hiện icon, tab đang chọn hiện icon + tên trong viên thuốc.
- Dòng tổng Kho rút gọn (Tồn kho 1,3tr đ), không xuống dòng.

## Bản 22 (Đợt C – chỉnh Nhật ký, Thư viện, các form)
- Nhật ký: ca đặt ở tương lai chỉ hiện ở "Cần làm" (không lặp ở "Đã làm"). Việc quá hạn tự dời sang hôm nay; bấm Xong ở việc quá hạn hỏi "Hoàn thành vào ngày…", ca dự kiến được chuyển thành ca đã làm vào ngày đó (kho cập nhật theo).
- Thư viện: thêm "Xem" (theo ngày/tuần/tháng) và "Xếp" (mới→cũ / cũ→mới) cùng kiểu với các trang khác; khung xem ảnh vừa một màn hình, canh giữa, thông tin gọn hơn.
- Thêm ca: loại công việc và lô chia 2 cột; Chu kỳ ra hoa/Thời tiết/Nhiệt độ gom thành khối "Thông tin thêm" ở cuối; Ghi chú dạng khung nổi như mục Phân thuốc/Công làm; nút chi tiết ca xếp lưới; emoji → icon.
- Thêm Phân thuốc/Vật tư: Chụp + Chọn nhiều ảnh lên đầu (icon); "Cách sử dụng" thành khung nổi 2 cột, chọn "Khác" hiện ô ghi rõ; Ghi chú nổi; liều lượng pha gọn không rớt dòng.
- Thêm Công thức: Tên → chọn thuốc/phân từ kho → liều lượng pha (gợi ý từ trang Phân thuốc, nước/lần pha) → thứ tự pha (chỉnh bằng mũi tên) → cách sử dụng (giống Phân thuốc) → thông tin thêm (loại, giai đoạn, ghi chú).

## Bản 23 (chỉnh form và hộp thoại)
- Nút Chụp / Chọn nhiều ảnh: icon + chữ canh giữa nút (mọi trang dùng chung).
- Mọi popup canh giữa màn hình khi nội dung ngắn (dài hơn thì cuộn như cũ).
- Thông báo/xác nhận hiển thị tiêu đề "Farm Diary" (hộp thoại riêng của app thay alert/confirm của trình duyệt).
- Công thức: thứ tự pha kéo thả để đổi chỗ (giữ ~0,25 giây hoặc chạm biểu tượng ba chấm rồi kéo), giống Tùy chọn trang.
- Thêm ca: tách "Phân thuốc đã dùng" và "Vật tư đã dùng" thành 2 khung; bỏ chữ "tối đa" lặp tồn kho (tồn chỉ ghi trong ô chọn, vẫn chặn vượt tồn); thêm nút "Xóa hết" phân thuốc; đổi công thức hoặc số lần pha thì tính lại số lượng, không cộng dồn; số tiền rút gọn.

## Bản 24 (chỉnh form ca, công thức)
- Thêm ca: dòng phân thuốc/vật tư gọn – ô chọn chỉ ghi tên, ô số lượng nhỏ lại, bên cạnh ghi rõ "đơn vị · còn N" (không còn "…"); dòng gợi ý liều/cách dùng xuống dòng đầy đủ.
- Phối nhiều công thức: thêm công thức nào cũng được, mỗi công thức có số lần pha riêng (chip có nút bỏ); vật tư trùng nhau gộp một dòng; đổi số lần pha thì tính lại.
- Chi tiết công thức: xếp lại cân đối (nhãn trái – giá trị phải), "Cách dùng" thành các nhãn viên thuốc, nhãn loại xuống dưới tên.
- Thêm ca sau 21h: ngày mặc định là hôm sau (đến khi chọn ngày khác; nếu đang xem ngày khác ở Nhật ký thì dùng ngày đó).

## Bản 25 (việc cần làm mở lại ca, kho chỉ trừ khi làm xong)
- Hôm nay/Nhật ký: bấm vào việc cần làm của ca dự kiến → mở lại chính ca đó để sửa đầy đủ (việc nhắc thường vẫn dùng form sửa gọn).
- Ca ở tương lai chưa hoàn thành KHÔNG trừ kho: form ghi chú "Ca dự kiến: kho chưa bị trừ, chỉ trừ khi bấm Xong"; khi bấm Xong (chọn ngày hoàn thành) mới tạo phiếu xuất kho, thiếu kho thì báo. Chi tiết phân thuốc/vật tư có dòng "Dự kiến dùng (chưa trừ)". Ca dự kiến cũ lỡ đã trừ kho được tự hoàn lại khi mở app.

## Bản 26 (23/11/2026)
- Kéo xuống để tải lại app: ở lại đúng trang đang xem (trang, tab con, ngày/tháng, bộ lọc Thư viện, vị trí cuộn) thay vì về Hôm nay. Lưu bằng sessionStorage nên đóng hẳn app thì mở lại vào Hôm nay như thường.
- SW cache nknn-v28.

## Bản 27 (23/11/2026) – Bước 3 (C3), phần 1
- Trang Tiền: tab Công (số tiền không xuống dòng, bỏ số lặp, ngày dd/mm); tab Tạm ứng (4 cột đều nhau, số lớn tự rút gọn); tab Chi phí (icon thay emoji, nhóm theo loại, gọn chữ); Thống kê (icon SVG, rút gọn chữ dài).
- Form Chi phí / Tạm ứng / Nhập-Xuất kho / Thu hoạch / Chu kỳ / Nhắc việc: nút theo lưới `.act`, thứ tự Hủy – (Xóa) – Lưu.
- Cài đặt, Sao lưu: nút vào lưới, icon SVG thay emoji, tiêu đề thẻ cùng cỡ.
- SW cache nknn-v29.

## Bản 28 (23/11/2026) – Bước 3 (C3), phần 2 + màn hình lớn
- Quét hết emoji còn sót (✕ ＋ ⭐ 📅 ✎ ✓ 📌 🌧 💧 ☰ …) → icon SVG hoặc bỏ; thông báo/toast không còn ký tự lạ.
- Thu hoạch: dòng hạng gọn (A/B/C/Dạt/Kem), ô Đợt số + Ngày cắt vừa hàng. Tổng kết mùa: nút Vụ mới / Sửa vụ vào lưới `.act`. Tiêu đề nhóm `.gh` đúng khoảng cách.
- Màn hình lớn (≥720px): trang Hôm nay chia 2 cột cố định (`.icols`: cột trái việc chính, cột phải thẻ phụ), Ghi nhanh tự xuống dòng, thanh lọc Kho giới hạn 640px, thanh tháng canh trái cùng thanh tab. Giữ nguyên khung form dock bên phải ở ≥1000px.
- SW cache nknn-v30.

## Bản 29 (23/11/2026) – Màn hình lớn kiểu mới
- Cột trái (≥720px): thanh điều hướng, bên dưới là các nút công cụ xếp dọc (Hoàn tác, Làm lại, Lịch sử, Công thức, Cẩm nang, Cài đặt), dưới cùng là nút Thêm tròn lớn hơn (menu Thêm mở sang phải). Header chỉ còn logo + trạng thái đồng bộ.
- Trang Hôm nay: các ô xếp lưới theo HÀNG NGANG (thứ tự theo Tùy chỉnh trang), chiều cao mỗi ô là bội số của ô nhỏ nên hàng/cột thẳng nhau. Tách "Ghi nhanh" thành ô riêng (kéo cạnh Việc cần làm được).
- Trang Tiền: thanh Xem/Nhóm, chọn tháng và ô Tổng nằm một hàng ngang; thẻ dàn full màn hình; chỉ thu lại khi mở khung chi tiết bên phải.
- Màn ngang lớn (≥1000px, rộng hơn cao): tự phóng tỉ lệ (zoom tới 1.6×) để vừa khung hình.
- SW cache nknn-v31.

## Bản 30 (23/11/2026)
- Cột trái màn lớn: các mục thanh điều hướng và nút công cụ cùng nhịp cách đều 56px (nút điều hướng cao 50px, nút công cụ tròn 44px, khoảng cách 12px); màn thấp (<760px) tự thu nhỏ.
- Trang Tiền (màn lớn): thanh Công – Tạm ứng – Chi phí – Thống kê, Xem/Nhóm, chọn tháng và ô Tổng nằm chung một hàng; không đủ chỗ thì ô Tổng tự xuống dòng.
- SW cache nknn-v32.

## Bản 31 (23/11/2026)
- Hôm nay (màn lớn): Ghi nhanh gọn còn 1 ô (4 nút icon trên một hàng); Việc chưa hoàn thành gọn mỗi việc một dòng, tối đa 3 việc + "còn N việc nữa".
- Kho cần chú ý: sắp hết hiện tên + số còn (đỏ); đã hết chỉ hiện tên dạng nút bấm, không hiện "0 đơn vị".
- Tiền (màn lớn): một hàng 4 thẻ cùng kiểu viên thuốc: Công/Tạm ứng/Chi phí/Thống kê – Tháng – Tổng (thu nhỏ) – Xem/Nhóm.
- SW cache nknn-v33.

## Bản 32 (23/11/2026)
- Màn lớn: thanh đầu trang của MỌI trang (Nhật ký ngày/tuần/tháng/Ca làm, Kho Phân thuốc/Vật tư, Thư viện, Tiền, Thống kê) gom vào một hàng `.tbrow`, cùng kiểu viên thuốc cao 46px, nút tròn 38px, tab rộng 340px. Thứ tự: Tab – Tháng/ngày – Kho-bộ lọc – Tổng – Xem/Nhóm.
- SW cache nknn-v34.

## Bản 33 (23/11/2026)
- Màn lớn: chip "Hôm nay" nằm gọn trong thanh tháng; Nhật ký/Ngày dàn 3 ô (tổng quan – Cần làm – Đã làm) từ trái như trang Hôm nay (`nocal`).
- Cột trái hẹp lại (72px), căn thẳng hàng; thanh công cụ thành khung cùng nền/bo với thanh điều hướng, bước 56px đều nhau.
- SW cache nknn-v35.

## Bản 34 (23/11/2026)
- Điện thoại: thanh đầu trang kiểu viên thuốc như màn lớn (Tab – Tháng – Tổng – Xem/Nhóm, bộ lọc Kho), mỗi thanh một hàng đầy ngang, cùng chiều cao/nút tròn/select dạng viên; `wideFix()` gom `.tbrow` cả trên điện thoại.
- Kho cần chú ý (Sắp hết/Đã hết) đã dùng chung bố cục trên điện thoại: sắp hết hiện số còn (đỏ), đã hết chỉ hiện tên dạng nút.
- SW cache nknn-v36.

## Bản 35 (24/11/2026)
- Hàng lọc Kho (Tìm kiếm / Tất cả / Mới nhập / Thẻ): 3 ô chọn có độ rộng theo nội dung và dàn đều, mũi tên nhỏ gọn, cùng kiểu với các thanh khác (điện thoại + màn lớn). SW cache nknn-v37.

## Bản 36 (24/11/2026)
- Nhật ký: bỏ chế độ "Ngày" (chỉ còn Tuần / Tháng / Ca làm).
- Tuần và Tháng: bấm vào một Ca mở thẳng trang thông tin Ca; bấm nhắc việc mở form sửa nhắc việc; bấm vào ô ngày vẫn chọn ngày.
- SW cache: nknn-v38.

## Bản 37 (24/11/2026)
- Icon đồng bộ: xoay đúng chiều mũi tên (ngược chiều kim đồng hồ).
- Màn lớn, Nhật ký Tuần/Tháng: ô "Đã làm / Thứ" lên cùng hàng với thanh Tuần/Tháng (một hàng ngang, thời tiết ẩn ở ô này).
- SW cache: nknn-v39.

## Bản 38 (24/11/2026)
- Form Thêm ca: Lô / khu vực lên đầu tiên, Hình ảnh ngay sau đó; bỏ nút Thêm lô (chuyển vào Cài đặt → Lô / khu vực, có sửa/xóa).
- Loại công việc mới: Bỏ phân, Tưới phân, Tưới, Phun lá (gộp Phân bón lá + Bảo vệ thực vật), Đánh cỏ, Tỉa cành, Dọn cành, Dọn lá, Quét bông, Cột cành, Cột trái, Sửa chữa. Dữ liệu cũ tự quy đổi (Bón gốc → Bỏ phân; Phân bón lá/Bảo vệ thực vật → Phun lá; Dọn dẹp cũ → hiện là Dọn cành khi sửa ca).
- Giai đoạn mới: Phục hồi, Tích trữ dinh dưỡng, Nuôi bông xổ nhụy, Nuôi trái, Vào cơm, Thu hoạch; tự chọn theo tháng thứ N của vụ (1–2, 3–4, 5–7, 8–10, 11) hoặc trái đủ 120 ngày kể từ xổ nhụy → Thu hoạch. Bỏ tự gán ngày làm bông theo giai đoạn Tạo mầm.
- Tên ca tự đặt: Loại việc + tên phân thuốc/vật tư hoặc số phút tưới (VD "Phun lá Lazio Teen CC500EC", "Tưới 20p"); bỏ ô nhập tên.
- Thống nhất ô ngày (Tạm ứng, Chi phí, Chốt công); gộp ghi hoàn tác (mỗi thao tác lưu = 1 bước) và đồng bộ (gộp, ghi ngăn xếp hoàn tác 1 lần).
- Bỏ mọi prompt(): lô, vụ mùa, ca mẫu dùng form riêng.
- SW cache: nknn-v40.

## Bản 39 (24/11/2026)
- Loại công việc thêm: Xử lý cây bệnh, Phun thân cành / dưới tán.
- Lọc phân thuốc theo loại việc trong form ca: Bỏ phân / Tưới phân → nhóm Phân bón gốc; Phun lá → Thuốc BVTV + Phân bón lá (có liên kết "Hiện tất cả"; hàng đã chọn luôn còn trong danh sách).
- Bỏ nhóm "Chế phẩm sinh học" (hàng cũ tự chuyển sang Phân bón gốc).
- Tên ca: "Phân nở" → "Bỏ phân nở"; Kali/Lân… → "Bỏ Kali".
- Sửa lỗi mở form (Thêm ca / phân thuốc / vật tư / công thức) bị kéo xuống cuối: luôn mở từ đầu.
- Form công thức: danh sách chọn thuốc 1 cột, tên dài tự xuống dòng, kèm nhóm; dòng liều lượng và thứ tự pha không còn chồng lấn.
- SW cache: nknn-v41.

## Bản 40 (24/11/2026)
- Form Thêm ca: tên ca tự đặt hiện ngay ở đầu form (thay tiêu đề "Thêm ca làm việc").
- Loại công việc: hiện sẵn Phun lá, Phun thân cành, Tưới, Đánh cỏ, Bỏ phân; các loại còn lại trong "Loại khác…".
- Phân thuốc / Vật tư / Công làm / Thông tin thêm thu gọn, tự xổ ra khi đã có dữ liệu hoặc khi bấm.
- Mọi ô Ngày: bấm vào mở lịch (không nhập tay, bỏ icon lịch), chọn nhanh Tháng và Năm, nút Hôm nay.

## Bản 41 (24/11/2026)
- "Xử lý cây bệnh" và "Phun thân cành": phân thuốc chỉ hiện Thuốc BVTV và Phân bón lá (như Phun lá).
- Dòng Thêm thuốc / Thêm vật tư trong ca: ô chọn rộng 75%, bên cạnh là "Tồn kho"; số lượng ở hàng dưới.
- Form Thêm phân thuốc: Thành phần & Công dụng thu gọn; "Tồn ban đầu" → "Số lượng nhập" (trên Đơn vị tính) kèm ô Ngày nhập; phiếu nhập tính là nhập mới (source nhap_moi, tính vào chi phí mua).
- Lịch chọn ngày: ô Tháng/Năm và nút ‹ › dạng viên thuốc.

## Bản 42 (24/11/2026)
- Dòng Thêm thuốc / Thêm vật tư trong ca: ô chọn còn 60% để Tồn kho rộng hơn.
- Lịch chọn ngày: hàng T2–CN dạng viên, chữ xanh nổi bật.
- Nút Thêm: thứ tự Công thức, Chi phí, Vật tư, Phân thuốc, Nhân bản ca, Thêm ca (Chi phí mới vào nút Thêm).
- Chi phí: tách Xăng và Dầu (khoản "Xăng dầu" cũ vẫn giữ nhãn cũ).

## Bản 43 (24/11/2026)
- Ghi nhớ lần chọn xem/xếp cuối (localStorage nknn_pref): Thư viện (xem, xếp, loại), Nhật ký (Tuần/Tháng/Ca), tab Tiền, Thống kê, Kho (lọc, xếp, thẻ/bảng).
- Chữ trong các thẻ lọc/chọn (Tìm kiếm, Tất cả, Mới nhập, Bảng…) canh giữa.
- Việc chưa hoàn thành ở Hôm nay: bấm mở form ca đầy đủ (ca dự kiến → sửa chính ca; việc nhắc → ca mới nhân bản từ ca gốc).
- Tab Tạm ứng → "Trả công": chỉ còn Công – Trả – Còn (bỏ cột Ứng; tạm ứng cũ tính là đã trả). Form "Trả tiền công": chọn người nhận từ danh sách người đã có công, hiện 3 công gần nhất (Xem thêm), bỏ ô Loại. Chốt công cũng bỏ cột Ứng.
- Sửa ô tổng bị gom nhầm vào thanh đầu trang (thiếu số).
- Ô nhập tiền có dấu phân cách hàng nghìn: số tiền trả công/chi phí, đơn giá hàng, giá nhập, đơn giá công, giá thu hoạch.

## Bản 44 (24/11/2026)
- Trả tiền công: sau khi chọn người nhận hiện danh sách công chưa trả (3 công, Xem thêm, Chọn tất cả), tích chọn công cần trả → tự điền tiền công; công đã trả không hiện lại (labor.paidBy). Thêm ô "Trả nợ (nếu có)" (payments.debt, không trừ vào Công còn lại). Xóa khoản trả thì công hiện lại. Chốt công "Ghi đã trả hết" cũng đánh dấu các công đã trả.
- Nút Thêm: thêm "Trả công" dưới Chi phí.
- Hôm nay: gộp "Việc cần làm" + "Việc chưa hoàn thành" thành một ô "Ca làm dự kiến" (giao diện ô hero, thông tin như danh sách việc). Bấm vào ca → trang chi tiết ca (Sửa lưu đúng ca đó, Xóa, "Đã làm xong", "Chuyển về ca dự kiến"). Việc nhắc lại (VD Phun lá đợt tiếp) khi bấm được tạo thành ca dự kiến thật rồi mở.

## Bản 45 (24/11/2026)
- Mọi chỗ bấm vào ca dự kiến (Nhật ký, Hôm nay) đều mở trang thông tin ca trước (không mở thẳng form Sửa).
- Trang thông tin ca: hàng nút Đã làm/Chưa làm → Công thức · Nhân bản · Lưu mẫu (3 ô đều) → Sửa · Xóa (2 ô đều, có icon).
- Bấm Sửa từ trang thông tin: sau khi Lưu hoặc Hủy đều quay lại trang thông tin ca.

## Bản 46 (24/11/2026)
- Đổi mọi chữ "Cần làm" thành "Ca làm dự kiến".
- Trả công: bỏ dòng ngày dài; chỉ còn số tiền Công / Trả / Còn. Bấm Công → danh sách ngày công; Trả → các lần trả + công đã trả; Còn → công chưa trả.
- Nhãn ảnh: hộp chọn nhãn khi bấm "+ nhãn" (tự hiện sau khi chụp); danh sách nhãn thêm/xóa ở Cài đặt → "Nhãn hình ảnh" (settings imgTags).
- Tên file ảnh trên Drive lấy theo tên thuốc/vật tư (+ nhãn, ngày, mã ngắn); ảnh của ca lấy theo tên ca.

## Bản 47
- Trả công: "Chọn tất cả" nay bật/tắt đúng (chuyển thành "Bỏ chọn tất cả"), áp dụng cho toàn bộ danh sách kể cả phần "Xem thêm".
- Thư viện: chú thích dưới ảnh hiện tên thuốc/vật tư (nhãn Mặt trước/Mặt sau vẫn hiện trong khung xem ảnh và bộ lọc).

## Bản 48
- Ghi nhớ chế độ xem (Ngày/Tuần/Tháng, sắp xếp, tab…) chắc chắn hơn: lưu ngay sau mỗi lần bấm/chọn và khi thoát app, không phụ thuộc việc vẽ lại trang xong.
- Thư viện/xem ảnh: ảnh gốc được lưu vào máy ở lần xem đầu, các lần sau mở từ máy (không tải lại từ Drive); tự tải sẵn ảnh trước/sau trong khung xem. Ảnh nhỏ trong lưới vốn đã lưu trong máy.

## Bản 49
- Ghi nhớ chế độ xem: chỉ ghi sau khi đã khôi phục xong (tránh bị ghi đè bằng mặc định lúc khởi động), thêm bản sao dự phòng trong IndexedDB.
- Cài đặt → "Hình ảnh trên máy": chọn Lưu hình về máy (mặc định) / Xem online; hiện số hình + dung lượng đã lưu; nút "Xóa bộ nhớ đệm hình ảnh" (chỉ xóa hình đã có trên Drive).

## Bản 50
- Cài đặt chia 2 tab: **Kết nối** (Kết nối web · Google, Thời tiết, Hình ảnh = Nhãn + Hình ảnh trên máy, Sao lưu & chuyển dữ liệu) và **Cài đặt vườn** (Lô / khu vực, Vị trí vườn, Số lượng cây, Tuổi trái, Nhắc tưới). Bỏ "Thử nén ảnh" (ảnh tải lên luôn được nén).
- Tiền: gộp Công + Trả công thành một tab **Công** (giao diện Trả công): xem theo Tuần / Tháng / Vụ / Tùy chỉnh ngày. Công và Trả theo kỳ đang chọn, Còn = tổng còn phải trả hiện tại. Bấm Công / Trả / Còn xem danh sách (theo kỳ). Tab còn: Công · Chi phí · Thống kê.
- Các thẻ viên thuốc ở trang Tiền và Cài đặt vừa đủ nội dung, không dàn hết màn hình.

## Bản 51
- **Sửa lỗi bản 50**: form Trả tiền công (thêm và sửa) bị lỗi do mất khai báo biến → đã khôi phục; bấm một lần trả để sửa công đã trả hoạt động lại.
- Trang Công: thẻ tab trên cùng (Công / Chi phí / Thống kê) mở rộng như các trang khác; hàng chọn kỳ (Tuần / Tháng / Vụ / Ngày) và thẻ kỳ nằm chung một hàng vừa vặn ở mọi kiểu xem.
- Mỗi người có sẵn 2 mục xổ ra: "Danh sách công" (ngày · việc · tiền · Đã trả ›/Chưa trả) và "Các lần trả (bấm để sửa)" — bấm để sửa công nào đã trả. Trạng thái mở/đóng được nhớ.

## Bản 52
- Trang Công: thẻ Tuần / Tháng / Vụ / Tùy chỉnh mở rộng hết hàng; hàng dưới chia đôi 50%: thẻ kỳ (◀ ▶ tròn, chọn vụ, hoặc 2 ô ngày) | thẻ xem danh sách **Theo tên / Theo việc**.
- Theo việc: mỗi loại công việc một thẻ (tổng tiền, số công, số người) + danh sách công (ngày · người · tiền · Đã trả/Chưa trả). Lựa chọn được nhớ.

## Bản 53
- Trang Công: thẻ kỳ rộng 75% (hiện đủ ngày, không còn "…"); thẻ Theo tên / Theo việc gọn còn 25%, một viên thuốc 2 nút "Tên | Việc".

## Bản 54
- Trang Công: thẻ kỳ 60% / thẻ Theo tên – Theo việc 40% (chữ đầy đủ).
- Trang Chi phí làm theo thiết kế trang Công: dùng chung hàng chọn kỳ Tuần / Tháng / Vụ / Tùy chỉnh (cùng kỳ với trang Công), thẻ Theo loại / Theo ngày, thẻ Tổng cộng (Tổng chi · Số khoản · Bình quân + nút Thêm chi phí), mỗi loại (hoặc mỗi ngày) một thẻ có tổng tiền, % và danh sách khoản chi xổ ra (bấm để sửa).

## Bản 55
- Bấm vào ô Tháng hoặc Tuần (trang Công, Chi phí, Nhật ký, và thanh tháng ở các trang khác) → hiện danh sách chọn: Tháng = 12 tháng của năm, Tuần = các tuần trong năm; có nút ◀ ▶ đổi năm, mục hiện tại được tô màu.
- Hiệu ứng chuyển trang: trượt nhẹ + mờ dần khi đổi trang/tab (hướng theo thứ tự thanh điều hướng); tự tắt nếu máy bật "giảm chuyển động". Hộp thoại/lịch hiện có hiệu ứng phóng nhẹ.

## Bản 56
- Chuyển trang mượt hơn: dùng View Transitions API (trình duyệt tự dựng ảnh cũ/mới, chạy trên GPU) – trang cũ mờ nhanh, trang mới trượt vào ~0.26s; dựng xong nội dung rồi mới đổi nên không còn giật/nháy.
- Cuộn về đầu trang thực hiện cùng lúc đổi trang (không còn cuộn trước khi nội dung đổi).
- Trình duyệt chưa hỗ trợ: tự dùng hiệu ứng CSS cũ; bật "giảm chuyển động" thì tắt hiệu ứng.

## Bản 57
- Thanh điều hướng không còn "bay vào" khi chuyển trang: cuộn về đầu trang lúc đổi trang không còn kích hoạt hiện/ẩn thanh; thanh nav và nút + tách khỏi hiệu ứng chuyển trang (đứng yên).
- Trượt ngón tay qua lại giữa các icon thanh điều hướng không còn đổi trang (chỉ chạm nhấc đúng icon mới chuyển; kéo >10px bị bỏ qua); thanh nav `touch-action:none` để nhấn giữ + kéo sắp xếp hoạt động ổn định.

## Bản 58
- Thanh điều hướng kiểu iOS: chạm giữ một icon rồi trượt qua lại → trang chuyển theo ngay dưới ngón tay (sửa lại bản 57 đã hiểu sai), có rung nhẹ mỗi lần qua icon.
- Viên nền (pill) trượt/giãn mượt theo icon đang chọn (lò xo), phóng to nhẹ khi đang giữ; tab đang chọn mở rộng có animation; sáng/tối đều có.
- Trượt nhanh qua nhiều tab: chỉ hiển thị trang mới nhất (bỏ qua lần dựng cũ), bỏ hiệu ứng chuyển trang khi đang trượt, lịch sử trình duyệt chỉ thêm 1 mục.
- Nhấn giữ ~0,5 giây rồi kéo vẫn là sắp xếp icon.

## Bản 59
- Hết lag khi trượt thanh điều hướng: trước đây mỗi icon đi qua là dựng lại cả trang; nay khi trượt chỉ di chuyển viên nền (rất nhẹ), trang chỉ được dựng MỘT lần khi ngón dừng ~0,2 giây trên một tab hoặc khi nhấc tay.

## Bản 60
- Dựng sẵn khung các trang để chuyển tab tức thì: app lưu HTML của từng trang (Hôm nay, Nhật ký, Kho, Thư viện, Tiền…) trong bộ nhớ; chuyển tab/trượt thanh điều hướng hiện ngay bản đã lưu (~1–3 ms), sau đó nạp dữ liệu mới ngầm rồi cập nhật nếu có thay đổi (không cập nhật khi đang nhập liệu/mở cửa sổ).
- Tự dựng sẵn các tab ~2,5 giây sau khi mở app, và dựng lại ngầm 1,5 giây sau mỗi lần dữ liệu đổi (lưu, đồng bộ về), nên số liệu luôn mới khi bạn chuyển tab. Hoạt động offline (chỉ dùng dữ liệu trên máy).
- Thao tác sửa/lưu trong trang vẫn dựng lại bình thường như cũ.

## Bản 61
- Bấm ô/viên thuốc trên thanh đầu trang (Công | Chi phí | Thống kê, Tuần/Tháng/Vụ, Tuần/Tháng/Ca làm, ◀ ▶ …) → CHỈ phần nội dung bên dưới trượt vào, thanh thẻ đứng yên: bấm ô bên trái → nội dung trượt từ trái sang, bấm ô bên phải → trượt từ phải sang (◀ trái, ▶ phải). Áp dụng mọi trang có thanh thẻ.
- Giảm lag lúc trang hiện ra: bỏ View Transitions (phải chụp ảnh cả trang), chuyển trang dùng hiệu ứng CSS nhẹ chạy trên GPU.

## Bản 62
- Chuyển tab không dựng lại trang: khi rời một trang, app cất nguyên phần giao diện đã dựng (DOM) và khi quay lại chỉ gắn lại, không phân tích HTML/sắp xếp lại thanh thẻ/nạp lại ảnh nhỏ; dữ liệu mới vẫn nạp ngầm sau 0,5 giây rồi thay nếu khác.
- Trang Kho: bấm Phân thuốc / Vật tư → thanh thẻ đứng yên, chỉ phần dưới trượt (từ trái/phải theo ô).
- Viên nền thanh điều hướng dùng transform (mượt hơn, không bắt trình duyệt tính lại bố cục mỗi khung hình); việc dựng sẵn ngầm tạm dừng khi đang chạm màn hình.

## Bản 63
- Sửa thanh điều hướng thỉnh thoảng thụt xuống dưới màn hình khi chuyển/trượt tab: cuộn do đổi nội dung (trình duyệt tự chỉnh vị trí cuộn, nạp dữ liệu ngầm) bị hiểu nhầm là người dùng vuốt xuống. Nay bỏ qua cuộn khi đang chạm/trượt trên thanh điều hướng, 1,2 giây sau mỗi lần đổi nội dung, và tắt scroll-anchoring ở vùng nội dung.

## Bản 64
- Thanh điều hướng tự ẩn/hiện giờ CHỈ theo cử chỉ vuốt của ngón tay trên nội dung (vuốt lên = ẩn, vuốt xuống = hiện) — không còn dựa vào sự kiện cuộn, nên mọi lần app tự đổi trang/cuộn/nạp dữ liệu đều không làm thanh thụt xuống nữa.
- Hiệu ứng trượt trang/nội dung không còn mờ hẳn về trong suốt (tránh nháy trang trống khi chuyển).

## Bản 65
- Tự cập nhật đáng tin cậy: nhiều khả năng điện thoại đang chạy mã CŨ dù đã deploy bản mới (service worker giữ cache, trang cũ không tải lại). Nay: tải file mới bỏ qua cache HTTP khi cài đặt, kiểm tra bản mới mỗi lần mở app/10 phút, và TỰ TẢI LẠI app khi có bản mới (nếu đang mở cửa sổ/nhập liệu thì tải lại khi thoát app).
- Hiện số bản trong Cài đặt › Kết nối (“Kết nối web · Google · bản 65”) để biết đang chạy bản nào.
- Chạm vào thanh điều hướng luôn làm thanh hiện ra, không bao giờ ẩn khi ngón tay đang trên thanh.

## Bản 66
- Thanh điều hướng: chạm bắt đầu ở thanh, nút +, tiêu đề hoặc vùng 150px dưới cùng thì không bao giờ làm thanh ẩn; chỉ vuốt DỌC thật sự (dọc nhiều hơn ngang) trên nội dung mới ẩn/hiện.
- Thêm ghi chẩn đoán: nếu thanh điều hướng vẫn tụt xuống khi chạm, app ghi lại thông số (vị trí, visualViewport, class…) và hiện ở Cài đặt › Kết nối (dòng “NAV-LỖI …”) để chụp màn hình gửi cho mình.

## Bản 67
- TÌM RA NGUYÊN NHÂN lỗi thanh điều hướng bị thụt xuống + phóng to khi bấm tab: hiệu ứng chuyển trang dịch chuyển cả vùng nội dung sang ngang 24px nên trang bị “tràn ngang”; trình duyệt điện thoại mở rộng khung nhìn (innerWidth 412→436, innerHeight 860→911) làm thanh cố định ở đáy bị lớn ra và tụt xuống, khoảng 2 giây sau mới trở lại bình thường. Đã tái hiện và đo được trong trình duyệt giả lập.
- Sửa: hiệu ứng chuyển trang nay trượt từng khối bên trong (không dịch chuyển cả vùng nội dung) và vùng nội dung cắt phần tràn (`overflow-x: clip`). Đo lại: innerWidth luôn 412, thanh điều hướng đứng yên ở mọi lần chuyển tab/bấm ô.

## Bản 68
- Sửa lỗi sau khi trượt thanh điều hướng, cuộn/di chuyển ngón tay hoặc chuột ở bên phải màn hình thì trang nhảy về Tiền: trạng thái “đang trượt trên thanh” không được xoá khi nhấc tay, nên mọi chuyển động sau đó vẫn bị hiểu là trượt trên thanh và chọn tab gần nhất theo vị trí (bên phải = Tiền). Nay trạng thái chỉ tồn tại khi ngón tay còn đang đặt trên thanh.

## Bản 69
- Bỏ dòng chẩn đoán "NAV-LỖI" (chỉ là nhật ký debug thanh điều hướng, không phải lỗi đồng bộ).
- Cài đặt › Kết nối: thẻ **Giao diện** – chủ đề Tự động/Sáng/Tối, 8 màu giao diện + chọn màu tùy ý, nút Về mặc định; lưu máy và đồng bộ giữa các thiết bị.
- Thêm theme.js, icon trăng.

## Bản 70
- Safari iOS: ép biểu tượng thanh điều hướng luôn hiện (kích thước/ngăn xếp lớp rõ ràng, nav isolation, viên nền z-index 0, translate3d).

## Bản 71
- Safari iOS 27: thanh điều hướng trống → gỡ toàn bộ `view-transition-name` (pgview/pgnav/pgfab) còn sót từ bản 56 (không còn dùng); thêm dòng chẩn đoán "nav N nút…" ở Cài đặt › Kết nối.

## Bản 72
- Thanh điều hướng: ở Cài đặt (không tab nào sáng) viên nền ẩn đi thay vì kẹt sai chỗ; viên nền tự canh lại khi thanh đổi bề rộng (nút Thêm ẩn/hiện).
- Icon "Hôm nay" theo thời tiết hiện tại (Open-Meteo): nắng, nắng có mây, nhiều mây, sương mù, mưa, tuyết, dông, ban đêm hiện trăng; lưu 30 phút, chưa có tọa độ/mạng thì giữ icon nhà.
- Thống kê: thanh chọn gọn (ô kỳ 40% + Vụ / hai ô ngày cùng hàng, chọn ngày tự áp dụng); tắt zoom khi chạm ô trên Safari (maximum-scale=1); biểu đồ Cột/Tròn cho Chi phí, Chi phí khác, Công làm, Hạng; "Công làm" chuyển sang Tiền chi; thêm khối "Chi phí khác theo loại" (điện, xăng, sửa chữa…).
- Nhật ký: thêm tab "Thống kê" (tưới, số lần làm, phút tưới) cạnh Ca làm; Thống kê chỉ còn Tiền chi / Tổng kết mùa.

## Bản 73
- Biểu đồ Cột/Tròn chỉ còn ở "Chi phí 12 tháng gần nhất" (tròn = tỷ trọng chi phí từng tháng); bỏ ở Chi phí, Chi phí khác, Công làm, Hạng.
- Icon "Nhật ký" chỉ hiện ngày, bỏ nhãn tháng.
- Trang Hôm nay: thẻ riêng "Âm lịch & tiết khí" (ngày/tháng âm, năm/tháng/ngày Can Chi, mùng 1/rằm, tiết khí hiện tại + tiết kế tiếp còn bao nhiêu ngày); tùy chỉnh bật/tắt/sắp xếp ở Tùy chỉnh trang.

## Bản 74
- iOS/Safari: thanh điều hướng trống sau bản 69 → nhận diện iOS (`html.ios`), dùng thanh đơn giản (không viên nền ::before, không transition, nút `.on` có nền trực tiếp, ép hiện icon/nhãn).
- Khởi động: `buildNav` bọc try/catch, nếu thanh trống sau khi dựng trang thì dựng lại; lỗi (nếu có) hiện "NAV-ERR …" ở Cài đặt › Kết nối.

## Bản 75
- Sáng/Tối: viết lại — mọi khối `@media (prefers-color-scheme)` chuyển thành luật theo `html[data-eff]` (một lần lúc tải); chỉ còn hai lựa chọn Sáng / Tối, không phụ thuộc chế độ của điện thoại (chưa chọn thì theo điện thoại). Hết lỗi "Sáng thành tối", "Tối tối hơn".
- Thêm ca: ô "Ngày kết thúc" (tùy chọn, có nút Xóa); ca nhiều ngày hiện ở mọi ngày trên lịch Tháng/Tuần/Đã làm (ngày tiếp theo có ↳), thẻ ca và chi tiết ghi khoảng ngày. Cần Code9.gs (thêm cột endDate vào sheet shifts); bản app cũng giữ endDate cục bộ khi kéo dữ liệu về.
- Logo: icon 192/512 cắt lại thành vuông đều, đầy đặn; icon maskable có vùng an toàn; thêm apple-touch-icon.png (iOS, nền đặc).
- Hôm nay: thẻ "Mặt trời & mưa hôm nay" (bình minh, hoàng hôn, giờ nắng đỉnh điểm + UV, giờ có mưa kèm lượng và xác suất; Open-Meteo, lưu tạm 45 phút).

## Bản 76
- Sáng/Tối: giữ `color-scheme: light dark` ở gốc để trình duyệt/WebView không tự làm tối thêm; chỉ còn 2 nút Sáng / Tối, độc lập với chế độ điện thoại; thêm dòng chẩn đoán "Đang dùng … · điện thoại đang để …" trong thẻ giao diện.
- Tùy chỉnh (Hôm nay / Nhật ký / Thống kê / công thức): cuộn được hộp để bấm Lưu/Hủy — hàng kéo thả dùng `touch-action: pan-y`, chỉ chặn cuộn khi đang kéo bằng tay nắm ⋮.
- Backend: Code9.gs (v1.9.0) đã vá lên Apps Script, chạy `setup`, triển khai phiên bản 11 (URL không đổi).

## Bản 77
- Giao diện: trả lại nút "Hệ thống" (theo điện thoại) cạnh Sáng / Tối.
- Form ca: ô tích "Ca kéo dài nhiều ngày"; chỉ khi tích mới hiện "Ngày kết thúc", không tích = ca kết thúc ngay trong ngày.
- Ca làm dự kiến: nút "Đang làm" (bấm lại để bỏ) + nhãn Đang làm ở Hôm nay/chi tiết; ca dự kiến có ngày kết thúc mà đến ngày vẫn chưa Đang làm/Đã làm thì mỗi ngày tự dời lên 1 ngày (cả ngày kết thúc).
- Cài đặt vườn: thẻ "Nhắc cập nhật ca làm" (bật/tắt + giờ, mặc định 22:00) → chuỗi sự kiện lặp hằng ngày trong Google Calendar. Cần Code10.gs (v1.10.0: cột shifts.doing + action dailyCheck).

## Bản 78
- Sáng/Tối: chế độ Sáng đặt `color-scheme: only light` (meta + gốc trang) để chặn WebView/trình duyệt tự làm tối thêm khi điện thoại bật dark mode; Tối đặt `dark`; Hệ thống đặt `light dark`. (Chưa xác nhận trên S24 Ultra.)
- Nhắc ca làm hằng ngày chuyển sang thông báo của app (không dùng Google Calendar nữa; app tự gỡ nhắc Calendar cũ): đến giờ (mặc định 22:00) gửi thông báo, bấm vào mở danh sách ca hôm nay với 3 nút Chưa làm (dời cả ca sang ngày mai) / Đang làm / Đã làm; nếu thông báo không tới được thì danh sách tự hiện khi mở app sau giờ nhắc. Thẻ cài đặt có nút "Xem ca hôm nay" và "Gửi thử thông báo".

## Bản 79
- Cài đặt: khi vào Cài đặt, thanh tìm kiếm thay cho thanh điều hướng (nút nhà bên trái để về Hôm nay); gõ để lọc thẻ ở cả hai tab Kết nối và Cài đặt vườn (không phân biệt dấu); xóa ô tìm thì trở lại như cũ.
- Hôm nay: bỏ khối "Việc chưa hoàn thành" (khỏi danh sách Tùy chỉnh); thẻ âm lịch: ngày dương to, ngày âm nhỏ hơn bên dưới.
- Tùy chỉnh mọi trang: nút Lưu / Mặc định / Hủy nổi cố định ở đáy hộp thoại, không cần cuộn xuống.
- Thông báo nhắc ca: tiêu đề ngắn "Nhật ký vườn", nội dung "Cập nhật ca làm hôm nay", icon có viền an toàn + badge đơn sắc (badge-96.png), rung nhẹ.

## Bản 80
- Trang Hôm nay: bỏ dòng ngày trên lời chào (tránh trùng ngày dương lịch).
- Giao diện lớn, trang Cài đặt: thanh tìm kiếm nhỏ lại 40%, canh giữa màn hình; thanh điều hướng và thanh công cụ giữ nguyên vị trí (ẩn bằng visibility, không đổi bố cục) nên không còn đè lên "Diary".
- sw.js: nknn-v82.

## Bản 81
- Cài đặt chia 3 tab: Cài đặt app (Giao diện, Vuốt chuyển trang, Nhắc cập nhật ca làm) · Kết nối · Cài đặt vườn.
- Mọi mục cài đặt thu gọn, chỉ hiện tên; bấm vào mới xổ ra (nhớ trạng thái mở trong phiên; tìm kiếm tự mở mục khớp).
- Nút "Tùy chỉnh trang cài đặt" (cuối mỗi tab): ẩn/hiện và đổi thứ tự các mục theo từng tab.
- Vuốt ngang chuyển trang theo thứ tự thanh điều hướng (ở Cài đặt: chuyển giữa 3 tab); bật/tắt ở Cài đặt app › Vuốt chuyển trang.
- Thanh tìm kiếm: rộng 60%, canh giữa, ẩn khi cuộn xuống; nền blur có ánh sáng theo màu giao diện.
- sw.js: nknn-v83; APP_V 81.

## Bản 82
- Cài đặt: bỏ nút Tùy chỉnh; giữ nút nhà trên thanh tìm kiếm để mở Tùy chỉnh trang cài đặt. Thanh tìm kiếm kiểu thanh điều hướng (viên bo, nút/ô dạng viên) nhưng vẫn nền blur có ánh sáng theo màu giao diện.
- Vuốt chuyển trang / tab: phần thẻ phía trên đứng yên, chỉ nội dung bên dưới trượt.
- Nhật ký: ca dự kiến nhiều ngày hiện ở mọi ngày trong khoảng, kèm nhãn "Đang làm" / "Chưa làm" (không còn lẫn vào "Đã làm"); ca ở tương lai luôn là ca dự kiến (tự bổ sung nhắc kế hoạch còn thiếu); bấm ca ở Hôm nay và ở Nhật ký đều mở cùng một trang thông tin ca.
- Nút Lưu / Hủy / Xóa cuối mọi form (hộp thoại) nổi cố định ở đáy, canh phải; nút Đóng (X) góc phải trên cũng nổi khi cuộn.
- Hôm nay: icon mặt trăng trên thanh điều hướng đổi tròn/khuyết theo ngày âm lịch; "Mặt trời & mưa" sau 18h tự chuyển sang ngày hôm sau.
- Thư viện: mặc định xem theo Tháng (áp một lần cho cả máy đã lưu chế độ cũ).
- sw.js: nknn-v84; APP_V 82.

## Bản 83
- Menu ca làm: ca đã làm có thêm nút "Đang làm" (chuyển thẳng, không cần qua "Chưa làm"), cạnh nút "Chưa làm".
- Ca dài ngày: "Đang làm" ở ngày đầu thì các ngày sau vẫn hiện "Chưa làm"; nút "Hôm nay chưa làm · dời lịch 1 ngày" (ca đang làm: kéo dài ngày kết thúc thêm 1, ví dụ 22–26 → 22–27; ca chưa bắt đầu: dời cả ca); nút "Kết thúc" (hoàn thành sớm: ngày kết thúc = hôm nay). Ca đang làm quá hạn tự kéo dài đến hôm nay. Nhắc 22h cũng có "Kết thúc" cho ca dài ngày.
- Cài đặt app › "Vị trí thanh tab": Ở trên / Ở dưới (điện thoại): thanh tab + thanh chọn kỳ của mỗi trang nằm sát thanh điều hướng, kiểu kính mờ.
- Thanh điều hướng: nền kính mờ + ánh sáng theo màu giao diện như thanh tìm kiếm; thanh tìm kiếm cùng chiều cao/kiểu viên với thanh điều hướng. (Không áp dụng trên iOS để tránh lỗi hiển thị cũ.)
- Nút Đóng chuyển xuống cuối thanh nút nổi, góc dưới phải (không còn nút X ở góc trên).
- sw.js: nknn-v85; APP_V 83.

## Bản 84
- Thanh tìm kiếm Cài đặt bo tròn giống thanh điều hướng (30px, nút 24px).
- Thanh tab ở dưới: bỏ nền/viền/blur, ẩn khi cuộn cùng thanh điều hướng.
- Ca nhiều ngày: các ngày tương lai hiện "Chưa làm" (mục Ca làm dự kiến) thay vì "Đã làm".
- Bấm ◀ ▶ trong Tháng: tháng hiện tại chọn ngày hôm nay thay vì ngày 1.

## Bản 85
- Bỏ thanh ngang nền của nút Lưu/Hủy nổi (chỉ còn nút nổi).
- Nút +: ở Nhật ký/Phân thuốc/Vật tư bấm = thêm ca/phân thuốc/vật tư mới; giữ ~0,45s = menu đầy đủ; trang khác như cũ.
- Menu mở: nền tối + blur phủ cả thanh tab/điều hướng; các nút trượt lên lần lượt.
- Bỏ lớp xanh khi chạm (tap-highlight) ở ô xổ ra.

## Bản 86
- Nhật ký › Tháng: bỏ dòng tóm tắt dưới lịch và số "đã làm / dự kiến" trong thẻ ngày.
- Tuần: nút sắp xếp ngày (T2→CN / CN→T2) cạnh "Hôm nay"; nút tuần và ngày thu gọn.
- Ca làm: bỏ Tổng chi; Thống kê: bấm "Tổng chi" xem danh sách việc. Chỉ tính ca đã làm/đang làm (ca dự kiến chưa làm không tính ở Thống kê, Công/Trả công, thẻ ca).
- Thống kê: thanh thời gian thành thanh riêng, nút mũi tên đổi vị trí trên/dưới.
- Giữ thẻ tab rồi trượt: ngang = lướt qua tab, dọc = tab trước/sau; vuốt ngang trên lịch Tháng/Tuần = đổi tháng/tuần.
- Nút Hủy ở form thêm: nền blur thay vì trong suốt.

## Bản 87
- Nhật ký › Tháng: bỏ "Tóm tắt ngày đang chọn" và "Việc đã làm trong ngày" (cả trong Tùy chỉnh); "Ca làm dự kiến" → "Ca làm trong ngày" với thẻ Chưa làm (đỏ) / Đang làm (xanh dương) / Đã làm (xanh lá).
- Tuần: nút T2→CN to hơn, ô Tuần nhỏ lại.
- Ca làm: số ca đưa lên cạnh thanh tháng (7:3).
- Thống kê: thanh thời gian gọn (nửa chiều cao) nằm trong cụm thanh tab trên cùng + dòng khoảng ngày; bỏ nút đổi vị trí (theo cài đặt Vị trí thanh tab).
- Chạm thẻ tab rồi trượt là chọn luôn (không cần giữ 0,4s).

## Bản 88
- Thanh tab ở dưới: đảo thứ tự các thanh (thanh Tuần/Tháng/Ca làm/Thống kê sát thanh điều hướng, thanh tháng/bộ lọc ở trên) cho mọi trang.
- Ca làm: nút đếm số ca đồng bộ ở mọi dạng xem (Theo tháng/vụ/tất cả), tỉ lệ 7:3 cạnh thanh tháng/vụ.
- Thống kê: thanh Tháng/Trước/Quý/Vụ/Tùy ý/Tất cả + khoảng ngày gọn (dd/mm–dd/mm) chung 1 viên thuốc 7:3, bỏ số ca.
- Bấm ô tìm kiếm ở thanh dưới: không đẩy cả trang lên (viewport interactive-widget=resizes-content + giữ vị trí cuộn).

## Bản 89
- Trang Tiền (Công/Chi phí): thanh thời gian và thanh Tuần/Tháng/Vụ/Tùy chỉnh gộp thành 1 hàng 7:3 (trái: ◀ kỳ ▶ / chọn vụ / 2 ô ngày; phải: viên thuốc chọn kiểu xem).
- Thống kê: Tháng/Trước/Quý/Vụ... thành 1 viên thuốc chọn (7) + ô ngày (3).
- Sửa thanh tab giật khi vào Ca làm (lề dưới 8px chỉ có ở dạng Ca làm); đồng bộ mọi thanh tab: cao 46px, đệm 4px, bo viên thuốc, khoảng cách 6px, flex cố định.
- APP_V 89, cache nknn-v91.

## Bản 90
- Trang Tiền (Công / Chi phí / Thống kê): thứ tự thanh tab từ dưới lên = Điều hướng → Phân loại → Thời gian (wideFix điện thoại: seg, tabs, fbar, mbar). Thống kê dùng chung thanh thời gian Tuần/Tháng/Vụ/Tùy chỉnh (lbBars, lbRange) như Công/Chi phí; bỏ lựa chọn Tháng trước/Quý/Tất cả.
- Nhật ký: Tuần/Tháng/Ca làm/Thống kê cùng kiểu `.mbar.u7` (7 : 3): Tuần = nav + nút T2→CN (bỏ Hôm nay), Tháng = nav + Hôm nay, Ca làm = nav + số ca; Thống kê dùng lbBars.
- Tìm kiếm (Kho, Công thức, Cài đặt): body.srch ẩn thanh điều hướng + nút Thêm + các thanh tab khác, chỉ giữ thanh tìm kiếm.
- APP_V 90, cache nknn-v92.

## Bản 91
- Tùy chỉnh thứ tự ô Thống kê: sửa lỗi nút "Tùy chỉnh trang" (menu +) không mở ở Tiền › Thống kê (tra sai khóa `page` thay `pg`) và mở đúng bố cục Thống kê khi đang ở Nhật ký › Thống kê (`stats_work_layout`).
- Tìm kiếm mượt hơn: thanh điều hướng / nút Thêm / thanh tab khác mờ + trượt xuống (transition) thay vì biến mất đột ngột; bỏ chỉnh `bottom` của thanh tìm kiếm Cài đặt.
- Màn lớn: thanh tìm kiếm Cài đặt nhỏ gọn giữa màn hình, trả lại thanh điều hướng + nút Thêm; Cài đặt dạng danh sách dọc bên trái + khung nội dung bên phải (`.setm/.setl/.setp`, `setSel`, handler `setitem`, pcKey theo lựa chọn) cho cả 3 tab. Điện thoại giữ kiểu xổ xuống.
- APP_V 91, cache nknn-v93.

## Bản 92
- Tổng kết mùa: chọn vụ chuyển xuống thanh dưới kiểu Tháng (◀ chọn vụ ▶ + nút Sửa vụ / Vụ mới; handler `stsnav`).
- Tìm kiếm (điện thoại): thanh tìm kiếm trượt mượt khi bàn phím mở/đóng bằng FLIP (`el.animate` với `translate` khi `resize` thay đổi ≥80px) thay vì nhảy; màn lớn KHÔNG ẩn nav / nút + khi tìm kiếm nữa.
- Màn lớn: `html{scrollbar-gutter:stable}` để mở cửa sổ dài (xuất hiện thanh cuộn) không làm lệch thanh tìm kiếm.
- APP_V 92, cache nknn-v94.

## Bản 93
- Màn lớn: thanh kỳ (◀ kỳ ▶ + kiểu xem) rộng 400px, thanh Theo tên/Theo việc rộng 270px (Công, Chi phí, Thống kê) — hết bị cắt chữ.
- Kho (màn lớn): ô gõ tìm kiếm hiện thành khung nổi ngay dưới thanh, thanh công cụ giữ nguyên kích cỡ và vị trí.
- Tổng kết mùa: bỏ nút Vụ mới / Sửa vụ trong thẻ; Cài đặt vườn thêm thẻ "Vụ mùa" (danh sách + Sửa + Vụ mới) và "Xuất thống kê (CSV)" (bỏ nút Xuất CSV cuối trang Thống kê).
- Tìm kiếm điện thoại: đổi trạng thái đúng lúc bàn phím co khung nhìn + FLIP theo vị trí thật (`take`/`apply` trong nav.js); thanh tìm kiếm sát bàn phím (bottom 8px), hết khoảng hở lớn.
- APP_V 93, cache nknn-v95.

## Bản 94
- Kho/Công thức (điện thoại): bấm tìm kiếm thì 3 nút lọc/sắp xếp/hiển thị biến thành ô nhập ngay trong thanh; thanh điều hướng + nút Thêm mờ đi ngay khi bấm (không đợi bàn phím).
- Thống kê: 2 nút Tiền chi / Tổng kết mùa cùng kích thước và kiểu với thanh Theo tên / Theo việc.
- Cài đặt vườn › Xuất thống kê: chọn mục cần xuất (Tổng chi; Tổng kết cuối mùa; Các ca làm + công làm; Tồn kho phân thuốc/vật tư), nhớ lựa chọn.
- Màn lớn: cửa sổ (thêm chi phí, xem ca, ảnh & thông tin vật tư/phân thuốc…) mở nổi giữa màn hình, không còn chia đôi/co trang nên các thanh phía trên không bị giật; bấm nền để đóng.

## Bản 95
- Màn lớn: cửa sổ (thêm chi phí, ca làm, ảnh & thông tin vật tư/phân thuốc, Thư viện) là khung nhỏ bên phải bắt đầu ngay dưới các thanh tab (giống Cài đặt), không phải cửa sổ nổi; các thanh phía trên đứng yên; khung Thư viện vừa chiều cao màn hình nên nút bấm không bị che.
- Điện thoại: bấm tìm kiếm (Kho, Công thức) mở ô nhập tại chỗ, không dựng lại trang nên không nhảy cuộn; thanh tìm kiếm chỉ dời xuống/lên đúng lúc bàn phím đổi (chờ tối đa 1,3 s), không còn xuống rồi lên.

## Bản 96
- Màn lớn: khung bên phải phủ lên (không co trang) nên Thêm chi phí hết vỡ bố cục, Thư viện không còn co/giật ảnh khi mở khung xem.
- Thống kê: thanh Tiền chi / Tổng kết mùa cùng cỡ nút, cỡ chữ, màu chữ với Theo loại / Theo ngày.
- Thanh điều hướng, tab, nút Thêm ẩn gần như ngay khi cuộn xuống (từ 8px); cuối trang luôn hiện lại để không chừa khoảng trống.

## Bản 97
- Tắt gợi ý/lịch sử nhập của trình duyệt (hiện đè lên bàn phím) ở mọi ô nhập chữ.
- Nhãn hình ảnh: viên thuốc, nút x tròn, 3 nhãn mỗi hàng, chữ co theo bề rộng.
- Cài đặt › Kết nối: tách "Nhãn hình ảnh" và "Hình ảnh tải về" (Tải tất cả, 30 ngày, 15 ngày, theo vụ; tải 3 hình song song, bấm lại để dừng; cần chế độ "Lưu hình về máy").

## Bản 98
- Cửa sổ chi tiết vật tư/phân thuốc: 4 nút Sửa · Gộp · Xóa · Đóng chia đều, nằm gọn trong khung (không bị cắt bên trái).
- Điện thoại: bấm vào bất kỳ ô nhập nào trong trang (vd. tên nhãn mới) thì ẩn thanh tab, thanh tìm kiếm cài đặt, thanh điều hướng; xong thì trả lại.
- Tìm kiếm Kho/Công thức: Enter hoặc đóng bàn phím (Back) → thu ô nhập, 3 nút lọc hiện lại, giữ bộ lọc đang gõ (nút kính lúp sáng); bấm kính lúp lại để gõ tiếp, bấm khi đang mở để xóa & đóng.

## Bản 99
- Chi tiết vật tư/phân thuốc: 6 nút gom vào 1 nút "Thao tác" nổi góc dưới phải; bấm mở 2 hàng × 3 nút: Nhập (xanh lá) · Xuất (xanh dương) · Sửa / Gộp · Xóa (đỏ) · Đóng, không icon.
- Tìm kiếm Kho/Công thức: ô nhập nổi phía trên thanh tab (không thay 3 nút lọc); gõ xong Enter hoặc đóng bàn phím thì tự xóa từ khóa và thu ô nhập, danh sách trở lại đầy đủ.

## Bản 100
- Chi tiết vật tư/phân thuốc: nút menu tròn (icon 3 gạch) nổi cố định góc dưới phải màn hình, không trôi theo khung khi cuộn; bấm mở 2 hàng × 3 nút.
- Tìm kiếm Kho/Công thức: Enter giữ nguyên từ khóa và bàn phím; thêm nút x cuối thanh để xóa nhanh (bàn phím vẫn mở); đóng bàn phím (Back) thì xóa từ khóa và thu thanh.

## Bản 101
- Menu thao tác (chi tiết vật tư/phân thuốc): xếp cột như nút +, nền mờ (blur) phía sau, các nút kính mờ có ánh sáng nhẹ (Nhập xanh lá, Xuất xanh dương, Xóa đỏ), xuất hiện lần lượt; nút menu nằm cao hơn; bấm nền để đóng.
- Cuộn: cuộn xuống là ẩn ngay thanh điều hướng, thanh tab, nút +; cuộn lên phải đủ ~70px (và chờ thêm 0,28 s) mới hiện lại; về đầu/cuối trang thì hiện.

## Bản 102
- Thanh "Theo tên / Theo việc" (Công) và "Theo loại / Theo ngày" (Chi phí) kéo dài hết chiều ngang trên điện thoại (trước chỉ chiếm 40%).
- Các ô bật/tắt trong Cài đặt (Vuốt chuyển trang, Nhắc hằng ngày, Xuất thống kê, Thông tin) đổi thành toggle trượt kiểu iOS/One UI, màu theo giao diện.
- Thanh tìm kiếm Cài đặt dài bằng thanh tab điều hướng (cùng lề 12px hai bên).

## Bản 103
- Điện thoại: ở mọi trang trừ Hôm nay, thanh Thời gian (`.tbrow>.mbar`) được ẩn; kéo nhẹ xuống ở đỉnh trang thì trượt ra, vuốt lên (hoặc cuộn xuống >60px) thì ẩn lại. Giống nhau khi thanh tab ở trên hoặc ở dưới.
- Khi tính năng bật, kéo-xuống-tải-lại của trình duyệt bị chặn ở các trang khác (`html.noptr`), chỉ còn ở trang Hôm nay.
- Cài đặt › Cài đặt app: thẻ "Thanh thời gian" có toggle bật/tắt (settings `tph`, localStorage `nknn_tph`).

## Bản 104
- Tóm tắt tuần: bấm "ca tuần này" → Nhật ký › Ca làm tự lọc **Theo tuần** (thêm lựa chọn Theo tuần + thanh ◀ Tuần này ▶, `caScope='week'`, `caWk`); bấm "tiền chi tuần này" → Thống kê › Tiền chi tự chọn **Tuần** (`lbKind='week'`).
- Mọi trang cho tùy chỉnh (Hôm nay, Nhật ký, Thống kê, Cài đặt trên điện thoại): **nhấn giữ một thành phần** → vào chế độ sắp xếp ngay trên trang: kéo (giữ 0,2 giây hoặc kéo nút ⋯) để đổi thứ tự, nút × xóa (ẩn), nút + ở cuối để thêm lại thành phần đang ẩn; thanh dưới Lưu / Mặc định / Hủy. Cách cũ (giữ nút nhà ở thanh tìm kiếm / nút Tùy chỉnh) vẫn dùng được.
- Thẻ Tưới: Giai đoạn là nút màu theo giao diện, bỏ dấu ngoặc.

## Bản 105
- Thống nhất tên: Tab phân chia (1) = thanh trên cùng (`.seg`/`.tabs`), Tab chức năng (2) = thanh lọc/phân loại (`.fbar`, `.ktb`), Tab chi tiết chức năng (3) = thanh thời gian (`.mbar`).
- Thư viện, Kho, Tiền (điện thoại): (2) và (3) ẩn sẵn; kéo nhẹ xuống ở đỉnh trang thì trượt ra **theo ngón tay** (thả quá ~35% thì mở hẳn, không thì thu lại); vuốt lên / cuộn xuống thì ẩn. Đổi trang hoặc đổi tab phân chia: ẩn sẵn ngay, không còn chạy ngược lên (trạng thái đặt trực tiếp trên phần tử mới, không dùng transition). Nhật ký không còn bị ẩn. Toggle ở Cài đặt app › Thanh thời gian.
- Thẻ Tưới (Hôm nay): nút Giai đoạn lên trên cùng, thông tin tưới bên dưới.
- Ca làm dự kiến (Hôm nay): mỗi ca có thêm dòng Giai đoạn · Lô · Loại việc (không chỉ tiêu đề + ngày).

## Bản 106
- Tìm kiếm Kho (điện thoại, cả thanh tab trên/dưới): ô nhập nằm ngay trên bàn phím (position fixed, bottom 10px), nút × cùng hàng; thanh tab dưới ẩn nền khi đang tìm.
- Tab (2)(3): sau khi kéo xuống hiện ra thì **giữ nguyên** khi cuộn/vuốt lên, chỉ ẩn lại khi đổi trang hoặc đổi tab phân chia. Áp dụng thêm cho Nhật ký (TP_PAGES: gal, pt, vt, cong, home).
- Hôm nay › Ca làm dự kiến: hiện **mọi** ca Đang làm / Chưa làm (bỏ giới hạn 14 ngày với ca dự kiến); ca dài ngày hiện 1 dòng kèm khoảng ngày (vd 27/11–30/11 (4 ngày)). Khi ca dài đang làm bị bỏ qua một ngày ("Chưa làm"): phần đã làm khép lại ở hôm qua, phần còn lại tách thành **ca dự kiến riêng** từ ngày mai (bản sao thông tin ca, không chép vật tư/công).

## Bản 107
- Tab (2)(3) ẩn/hiện: khóa theo **trang** (Kho Phân thuốc/Vật tư tính chung một trang). Đổi sang trang khác mới ẩn lại; đổi tab ngay trong trang (Công/Chi phí/Thống kê, Tuần/Tháng/Ca làm, Phân thuốc/Vật tư…) vẫn giữ nguyên.
- Hôm nay › Ca làm dự kiến: thêm cả ca **đã làm hôm nay**; mặc định hiện 3 ca không trùng tên (gần nhất), bấm "Xem thêm" xổ thêm 3 ca, bấm lần nữa xổ tất cả; nút × góc trên phải đóng lại về 3 ca.
- Nút kính lúp (Kho, Công thức, điện thoại): nổi ngay **trên nút Thêm**; khi thanh tab ở dưới thì nằm **bên phải thanh tab**. Nút kính lúp cũ trong thanh lọc được ẩn trên điện thoại.

## Bản 108
- Ca dự kiến nhiều ngày: ngày chưa bấm "Đang làm" vẫn là Chưa làm (đỏ); cuối ngày vẫn chưa làm → cả ca tịnh tiến sang ngày mới. Nếu đã bấm "Đang làm" → cuối ngày tự chuyển phần đã làm thành "Đã làm", phần còn lại tách thành ca dự kiến riêng (chưa làm), không liên quan phần đã làm.
- Hôm nay: nhãn đỏ "Chưa làm" / xanh "Đang làm" cho ca bao phủ hôm nay.
- Thanh tab ở dưới: nút kính lúp quay lại nằm trong thanh Tab chức năng, ở bên phải; thanh tab trên vẫn dùng nút nổi trên nút +.

## Bản 109
- Ca dài nhiều ngày tách theo từng ngày: bấm Xong ngày X → phần đến ngày X thành Đã làm, các ngày sau thành ca dự kiến riêng; bấm Chưa làm / Đang làm ở ngày cuối → chỉ ngày đó đổi, các ngày trước vẫn Đã làm (không còn bị kéo tịnh tiến theo).
- Kính lúp trong thanh tab chức năng (thanh tab dưới) theo màu giao diện.
- Bấm Cài đặt khi đang ở Cài đặt → quay lại trang trước.
- Nút Back mới: không chuyển theo lịch sử trang. Back đóng cửa sổ/ô tìm kiếm đang mở; nếu không có thì nhắc "Back lần nữa"; Back 2 lần liên tiếp (≤2,5 s) ở trang bất kỳ → Hôm nay; ở Hôm nay → hỏi Thoát/Ở lại.

## Bản 110
- Ca dài đang chờ: 3 nút Đang làm | Đã làm (xong riêng ngày hôm đó, các ngày sau thành ca dự kiến riêng) | Kết thúc (kết thúc cả ca dài). Ca 1 ngày vẫn là "Đã làm xong".
- Back: gài sẵn 4 mục lịch sử trong lúc chạm (không đẩy trong popstate, tránh trình duyệt bỏ qua → văng app); khoảng "2 lần liên tiếp" còn 1,2 giây.
- Chuyển trang: thanh Tab phân chia không còn trượt cùng nội dung (hết bị cắt mép phải).
- Kéo xuống hiện thanh Tab chức năng/chi tiết: bắt đầu từ bất kỳ đâu trên trang.
- Thông báo giữa màn hình hiện 1 dòng.

## Bản 111
- Thanh Tab phân chia (1) khi tab dưới: không còn bị lẹm mép trên lúc ẩn (2)(3) (min-height 46px).
- Tab dưới: nút kính lúp nằm trong thanh Phân thuốc/Vật tư, bên phải (Kho, Công thức); tab trên giữ nút nổi.
- Ca dài: Đã làm (từng ngày) không trừ kho; phần thuốc/vật tư chuyển sang phần còn lại, chỉ trừ kho một lần khi Kết thúc (cả tự động cuối ngày/dời lịch).
- 3 nút Đang làm | Đã làm | Kết thúc cùng một hàng.
- Lưới an toàn chuyển trang: sau 1,5 s nếu trang hiển thị không khớp trang đang chọn thì tự dựng lại.

## Bản 112
- Vuốt ngang chuyển trang: nhiều lần vuốt liên tiếp chỉ dời viên nền, trang dựng MỘT lần khi ngừng vuốt (giống vuốt thanh điều hướng) → hết dựng chồng chéo/sai trang/đơ.
- Tìm kiếm: bấm x = đóng ô tìm kiếm, ẩn bàn phím, trả thanh tab ngay; Back/Enter cũng trả thanh tab ngay (không chờ ~1 s).
- Back: gài sẵn 12 mục lịch sử (ít bị cạn → không còn thoát mà không hỏi); Thoát trong hộp hỏi: về mục gốc rồi đóng app, nếu hệ thống không cho đóng thì nhắc "Back thêm 1 lần".

## Bản 113
- Vuốt ngang chuyển trang đi theo ngón tay: nội dung (thanh Tab phân chia đứng yên) trượt theo tay; vuốt qua lại khi còn chạm thì trang giữ nguyên; chỉ khi nhấc tay mới chuyển (kéo ≥ ~28% bề rộng hoặc vuốt nhanh) hoặc bật lại. Viên nền thanh điều hướng báo trước trang sẽ tới. Áp dụng cả lịch Nhật ký (tháng/tuần) và tab Cài đặt; ở trang đầu/cuối có lực cản.
- Ô tìm kiếm: bấm x khi có chữ → xóa hết chữ (giữ ô mở); ô trống → đóng, ẩn bàn phím, trả thanh tab.
- Thoát: sau khi chọn Thoát không gài thêm lịch sử; về mục gốc, thử đóng, rồi Back lùi tối đa 3 lần; nếu vẫn chưa thoát thì nhắc Back thêm 1 lần.

## Bản 114
- Vuốt chuyển trang kiểu băng chuyền: trang/tháng/tuần/tab Cài đặt kế bên được dựng sẵn (ghost) và đi liền theo ngón tay, không còn khoảng trống; nhấc tay mới quyết định chuyển hay bật lại. Khi chuyển không chạy hiệu ứng trượt lần hai (hết giật). Áp dụng cho các trang thanh điều hướng, lịch Nhật ký (tháng/tuần) và tab Cài đặt.
- Thoát: sau khi chọn Thoát hiện nhãn "Bấm Back 1 lần nữa để thoát" (6 s), không gài thêm lịch sử trong lúc đó để Back hệ thống thoát hẳn app.

## Bản 115
- Vuốt trên ô Tháng/Tuần (Nhật ký): chỉ khối lịch trượt (có tháng/tuần kế bên đi liền), cả trang không chuyển; thanh tháng và danh sách ca cập nhật khi nhấc tay.
- Tải trước khung các trang: sau khi mở app, dựng sẵn khung các trang thanh điều hướng, các tab Cài đặt, tháng/tuần kế bên (lúc rảnh) → vuốt chuyển trang không còn chờ dựng; sửa lỗi trang thật không trượt theo ngón (do làm mới nền thay DOM giữa lúc kéo).
- Nhật ký nút Back (Cài đặt › Kết nối, mục "Nhật ký nút Back") để báo lỗi thoát.
