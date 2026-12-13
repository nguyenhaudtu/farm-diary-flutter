import 'package:material_ui/material_ui.dart';

/// Nhãn nút phân đoạn: luôn 1 hàng, tự co chữ khi hẹp (điện thoại).
Widget segLabel(String t) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(t, maxLines: 1, softWrap: false),
    );

/// Kiểu gọn cho nút phân đoạn: bớt đệm hai bên để đủ chỗ trên màn hình nhỏ.
const segStyle = ButtonStyle(
  padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 4)),
  visualDensity: VisualDensity.compact,
);

/// Màn hình hẹp: bỏ icon trong nút phân đoạn để nhãn đủ chỗ trên 1 hàng.
bool segNarrow(BuildContext context) => MediaQuery.sizeOf(context).width < 420;

/// Hàng nút bấm: luôn 1 hàng, các nút chia đều chiều ngang (nhãn dùng [segLabel] để tự co chữ).
Widget buttonRow(List<Widget> buttons) => Row(
      children: [
        for (var i = 0; i < buttons.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: buttons[i]),
        ],
      ],
    );
