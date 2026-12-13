import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/farm_queries.dart';
import 'package:farm_diary/data/repositories/shift_repository.dart';
import 'package:farm_diary/data/repositories/stock_repository.dart';
import 'package:farm_diary/data/repositories/undo_repository.dart';
import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/services/shift_weather.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late ShiftRepository shifts;
  final day = DateTime.now().add(const Duration(days: 3));

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    final undo = UndoRepository(db);
    shifts = ShiftRepository(db, undo, StockRepository(db, undo));
  });
  tearDown(() => db.close());

  test('loại việc tự thêm lưu cùng mã có sẵn, nạp lại đủ, nhân bản giữ nguyên',
      () async {
    final id = await shifts.create(ShiftInput(
      workTypes: const [WorkType.tuoi],
      extraWorkCodes: const ['x_cham_cay'],
      date: day,
      weather: 'Mưa',
    ));
    final row = await (db.select(db.shifts)..where((s) => s.id.equals(id))).getSingle();
    expect(row.workTypes, ['tuoi', 'x_cham_cay']);
    expect(row.weather, 'Mưa');
    expect(row.title, contains('Tưới'));

    final back = await shifts.inputOf(id);
    expect(back.workTypes, [WorkType.tuoi]);
    expect(back.extraWorkCodes, ['x_cham_cay']);
    expect(back.weather, 'Mưa');
    expect(back.asCopy(day).extraWorkCodes, ['x_cham_cay']);

    // Sửa: bỏ loại có sẵn, giữ loại tự thêm.
    await shifts.update(
        id,
        ShiftInput(
            workTypes: const [],
            extraWorkCodes: const ['x_cham_cay'],
            date: day,
            title: 'Chăm cây'));
    final r2 = await (db.select(db.shifts)..where((s) => s.id.equals(id))).getSingle();
    expect(r2.workTypes, ['x_cham_cay']);
  });

  test('nhãn mưa: chọn tay thắng; để trống thì theo lượng mưa Open-Meteo', () async {
    final y = '${day.year}-${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    await db.into(db.weatherDaily).insert(WeatherDailyCompanion.insert(
        id: y,
        date: DateTime(day.year, day.month, day.day),
        rain: const Value(12.5)));
    final auto = await shifts.create(
        ShiftInput(workTypes: const [WorkType.tuoi], date: day));
    final hand = await shifts.create(ShiftInput(
        workTypes: const [WorkType.phunLa], date: day, weather: 'Âm u'));
    final rain = await shifts.create(ShiftInput(
        workTypes: const [WorkType.donLa], date: day, weather: 'Mưa'));

    final list = await FarmQueries(db).watchShifts().first;
    Shift of(String id) => list.firstWhere((s) => s.id == id);
    expect(of(auto).rainMm, 12.5);
    expect(of(auto).rainTag, ShiftWeather.rain); // tự theo Open-Meteo
    expect(of(hand).rainTag, isNull); // chọn Âm u → không có nhãn mưa
    expect(of(rain).rainTag, ShiftWeather.rain);
  });
}