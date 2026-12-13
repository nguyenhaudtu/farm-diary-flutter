# Đóng góp cho Farm Diary

Cảm ơn bạn muốn góp sức! Một vài quy ước:

1. **Báo lỗi trước:** mở một Issue mô tả lỗi (máy, phiên bản app, các bước tái hiện, ảnh chụp nếu có) hoặc tính năng muốn thêm.
2. **Fork → nhánh mới → Pull Request** vào nhánh `main`. Mỗi PR một việc.
3. Trước khi gửi PR, chạy:
   ```bash
   dart run build_runner build --delete-conflicting-outputs
   flutter analyze
   flutter test
   ```
4. Quy ước giao diện và dữ liệu nằm trong [`CLAUDE.md`](CLAUDE.md) và [`docs/`](docs/):
   - Chuỗi hiển thị viết tiếng Việt, bọc `.tr` / `.trf([...])`, thêm bản dịch vào `lib/core/i18n/`.
   - Ngày lưu `YYYY-MM-DD`, hiển thị `dd/mm/yyyy`; tiền có dấu phân cách nghìn.
   - Không dùng emoji trong giao diện.
   - Không đưa mật khẩu, token, khóa API hay khóa ký vào mã nguồn.
5. Đổi cấu trúc 17 bảng dữ liệu thì phải giữ tương thích với `assets/apps_script/Code.gs`.

Mọi đóng góp được phát hành theo giấy phép [GPL-3.0](LICENSE).
