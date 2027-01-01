import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// Bản web trên iPhone / iPad. Không dùng kiểu "tải xuống" ở đây: iOS mở file
/// ngay trong khung app, tạm dừng trang và nhả khóa giữ kết nối CSDL → app
/// không đọc, không ghi được nữa. Chỉ dùng bảng chia sẻ (có "Lưu vào Tệp").
bool get iosWeb => kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
