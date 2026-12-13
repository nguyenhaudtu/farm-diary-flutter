import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/shift.dart';
import '../../../state/navigation/detail_state.dart';
import '../../details/master_detail.dart';

/// Bấm vào một ca: màn rộng → mở ở khung chi tiết bên phải; điện thoại /
/// tablet dọc → bảng trượt lên (nội dung `ShiftDetail`).
Future<void> showShiftActions(
  BuildContext context,
  WidgetRef ref,
  Shift shift,
) =>
    openDetail(context, ref, DetailRef.shift(shift.id));
