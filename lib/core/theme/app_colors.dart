import 'package:material_ui/material_ui.dart';

/// Màu ngữ nghĩa riêng của app (trạng thái ca, tồn kho, thu/chi),
/// tự đổi theo Sáng/Tối. Dùng: `Theme.of(context).extension<AppColors>()!`
/// hoặc `context.appColors`.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.planned,
    required this.inProgress,
    required this.done,
    required this.endedEarly,
    required this.stockOk,
    required this.stockLow,
    required this.stockOut,
    required this.moneyIn,
    required this.moneyOut,
  });

  final Color planned;
  final Color inProgress;
  final Color done;
  final Color endedEarly;
  final Color stockOk;
  final Color stockLow;
  final Color stockOut;
  final Color moneyIn;
  final Color moneyOut;

  static const light = AppColors(
    planned: Color(0xFF6B7280),
    inProgress: Color(0xFF1565C0),
    done: Color(0xFF2E7D32),
    endedEarly: Color(0xFFB26A00),
    // Chấm trạng thái Kho như bản cũ: Còn xanh, Sắp hết đỏ, Đã hết xám.
    stockOk: Color(0xFF2E7D32),
    stockLow: Color(0xFFD32F2F),
    stockOut: Color(0xFF757575),
    moneyIn: Color(0xFF2E7D32),
    moneyOut: Color(0xFFC62828),
  );

  static const dark = AppColors(
    planned: Color(0xFF9CA3AF),
    inProgress: Color(0xFF64B5F6),
    done: Color(0xFF81C784),
    endedEarly: Color(0xFFFFB74D),
    stockOk: Color(0xFF66BB6A),
    stockLow: Color(0xFFEF5350),
    stockOut: Color(0xFF8A8A8A),
    moneyIn: Color(0xFF81C784),
    moneyOut: Color(0xFFEF9A9A),
  );

  @override
  AppColors copyWith({
    Color? planned,
    Color? inProgress,
    Color? done,
    Color? endedEarly,
    Color? stockOk,
    Color? stockLow,
    Color? stockOut,
    Color? moneyIn,
    Color? moneyOut,
  }) {
    return AppColors(
      planned: planned ?? this.planned,
      inProgress: inProgress ?? this.inProgress,
      done: done ?? this.done,
      endedEarly: endedEarly ?? this.endedEarly,
      stockOk: stockOk ?? this.stockOk,
      stockLow: stockLow ?? this.stockLow,
      stockOut: stockOut ?? this.stockOut,
      moneyIn: moneyIn ?? this.moneyIn,
      moneyOut: moneyOut ?? this.moneyOut,
    );
  }

  @override
  AppColors lerp(covariant ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      planned: Color.lerp(planned, other.planned, t)!,
      inProgress: Color.lerp(inProgress, other.inProgress, t)!,
      done: Color.lerp(done, other.done, t)!,
      endedEarly: Color.lerp(endedEarly, other.endedEarly, t)!,
      stockOk: Color.lerp(stockOk, other.stockOk, t)!,
      stockLow: Color.lerp(stockLow, other.stockLow, t)!,
      stockOut: Color.lerp(stockOut, other.stockOut, t)!,
      moneyIn: Color.lerp(moneyIn, other.moneyIn, t)!,
      moneyOut: Color.lerp(moneyOut, other.moneyOut, t)!,
    );
  }
}

extension AppColorsX on BuildContext {
  AppColors get appColors =>
      Theme.of(this).extension<AppColors>() ?? AppColors.light;
}
