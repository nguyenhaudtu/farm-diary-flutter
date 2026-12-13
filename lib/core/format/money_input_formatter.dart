import 'package:flutter/services.dart';

import 'vn_format.dart';

/// Ô nhập tiền: tự chèn dấu chấm phân cách hàng nghìn khi gõ ("1.250.000").
/// Đọc giá trị bằng `VnFormat.parseMoney(controller.text)`.
class MoneyInputFormatter extends TextInputFormatter {
  const MoneyInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue();

    final value = int.tryParse(digits);
    if (value == null) return oldValue;
    final formatted = VnFormat.number(value);

    // Giữ con trỏ đúng vị trí tính theo số chữ số bên phải con trỏ.
    final cursor = newValue.selection.baseOffset.clamp(0, newValue.text.length);
    final digitsRight = newValue.text
        .substring(cursor)
        .replaceAll(RegExp(r'[^0-9]'), '')
        .length;
    var pos = formatted.length;
    var seen = 0;
    while (pos > 0 && seen < digitsRight) {
      pos--;
      if (RegExp(r'[0-9]').hasMatch(formatted[pos])) seen++;
    }
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: pos),
    );
  }
}
