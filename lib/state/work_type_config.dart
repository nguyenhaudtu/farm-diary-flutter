import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/services/work_type_config.dart';
import 'db_providers.dart';

/// Khóa cài đặt chứa loại công việc tự thêm / đổi tên / ẩn.
const workTypesKey = 'app.workTypes';

/// Cấu hình loại công việc; mỗi lần đổi được nạp vào `WorkTypeRegistry` để
/// mọi nơi hiển thị nhãn dùng chung.
final workTypeConfigProvider = StreamProvider<WorkTypeConfig>((ref) => ref
    .watch(settingsRepositoryProvider)
    .watch<String>(workTypesKey)
    .map((raw) {
      final c = WorkTypeConfig.parse(raw);
      c.apply();
      return c;
    }));