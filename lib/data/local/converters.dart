import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/models/farm_enums.dart';
import '../../domain/models/stock_item.dart' show StockKind;

/// Lưu danh mục theo `code` (đúng mã bản PWA / Sheets).
class CodeConverter<T extends Coded> extends TypeConverter<T, String> {
  const CodeConverter(this.values, {this.decode});

  final List<T> values;

  /// Đọc mã tùy biến (vd. ánh xạ mã cũ).
  final T Function(String code)? decode;

  @override
  T fromSql(String fromDb) => decode?.call(fromDb) ?? byCode(values, fromDb);

  @override
  String toSql(T value) => value.code;
}

/// Cột `j` (JSON) dạng danh sách chuỗi: `workTypes`, `plotIds`…
class StringListConverter extends TypeConverter<List<String>, String> {
  const StringListConverter();

  @override
  List<String> fromSql(String fromDb) {
    if (fromDb.isEmpty) return const [];
    final v = jsonDecode(fromDb);
    return v is List ? [for (final e in v) '$e'] : const [];
  }

  @override
  String toSql(List<String> value) => jsonEncode(value);
}

/// Cột `j` dạng danh sách object: `images`, `recipes.lines`, `items.methods`.
class JsonListConverter extends TypeConverter<List<Object?>, String> {
  const JsonListConverter();

  @override
  List<Object?> fromSql(String fromDb) {
    if (fromDb.isEmpty) return const [];
    final v = jsonDecode(fromDb);
    return v is List ? v : const [];
  }

  @override
  String toSql(List<Object?> value) => jsonEncode(value);
}

/// Cột `j` dạng object: `ser`, `mix`, `remind`.
class JsonMapConverter extends TypeConverter<Map<String, Object?>, String> {
  const JsonMapConverter();

  @override
  Map<String, Object?> fromSql(String fromDb) {
    if (fromDb.isEmpty) return const {};
    final v = jsonDecode(fromDb);
    return v is Map ? v.cast<String, Object?>() : const {};
  }

  @override
  String toSql(Map<String, Object?> value) => jsonEncode(value);
}

/// Các bộ chuyển đổi dùng trong `tables.dart`.
abstract final class Conv {
  static const stage =
      CodeConverter(GrowthStage.values, decode: GrowthStage.fromCode);
  static const stockKind = CodeConverter(StockKind.values);
  static const moveType = CodeConverter(StockMoveType.values);
  static const expense = CodeConverter(ExpenseCategory.values);
  static const payType = CodeConverter(PayType.values);
  static const paymentType = CodeConverter(PaymentType.values);
  static const recipeKind = CodeConverter(RecipeKind.values);
  static const grade = CodeConverter(HarvestGrade.values);
  static const reminderStatus = CodeConverter(ReminderStatus.values);
  static const strings = StringListConverter();
  static const list = JsonListConverter();
  static const map = JsonMapConverter();
}
