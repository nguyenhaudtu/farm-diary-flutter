import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/weather/weather_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, Object?> sample() => {
      'current': {'temperature_2m': 27.4},
      'daily': {
        'time': ['2026-11-29', '2026-11-30', '2026-12-01'],
        'temperature_2m_max': [30.1, 31.0, 29.5],
        'temperature_2m_min': [20.0, 21.2, 20.5],
        'temperature_2m_mean': [25.0, 26.0, 25.0],
        'precipitation_sum': [0.0, 6.4, 12.0],
        'precipitation_probability_max': [10, 70, 90],
        'uv_index_max': [8.2, 9.1, 6.0],
        'sunrise': ['2026-11-29T05:48', '2026-11-30T05:48', '2026-12-01T05:49'],
        'sunset': ['2026-11-29T17:20', '2026-11-30T17:20', '2026-12-01T17:20'],
      },
      'hourly': {
        'time': [
          for (var h = 0; h < 24; h++)
            '2026-11-30T${h.toString().padLeft(2, '0')}:00',
        ],
        'precipitation': [
          for (var h = 0; h < 24; h++)
            (h >= 14 && h <= 16) ? 2.0 : (h == 20 ? 0.4 : 0.0),
        ],
        'precipitation_probability': [
          for (var h = 0; h < 24; h++)
            (h >= 14 && h <= 16) ? 70 : (h == 20 ? 40 : 5),
        ],
      },
    };

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('đọc phản hồi: nhiệt độ, UV, xác suất, khung giờ mưa', () {
    final s = OpenMeteoParser.parse(sample(),
        lat: 12.6, lng: 108, now: DateTime(2026, 11, 30, 9));
    expect(s.tempNow, 27.4);
    expect(s.days.length, 3);
    final d = s.on(DateTime(2026, 11, 30))!;
    expect(d.rain, 6.4);
    expect(d.rainProb, 70);
    expect(d.uv, 9.1);
    expect(d.sunrise!.hour, 5);
    final w = s.rainOn(DateTime(2026, 11, 30));
    expect(w.map((e) => e.label), ['14h–17h', '20h–21h']);
    expect(w.first.mm, closeTo(6.0, 1e-9));
    expect(w.first.prob, 70);
    // Lưu / đọc lại cache.
    final back = WeatherSnapshot.fromJson(jsonDecode(jsonEncode(s.toJson())));
    expect(back!.days.length, 3);
    expect(back.rainOn(DateTime(2026, 11, 30)).length, 2);
  });

  test('nhiều mô hình: trung vị nhiệt độ, mưa khi đa số cùng báo', () {
    // 5 mô hình: tmax 29..33 → trung vị 31; ngày 1 chỉ 2/5 báo mưa → không
    // mưa; ngày 2 có 4/5 báo mưa → trung vị các mô hình mưa.
    const m = OpenMeteoParser.models;
    final json = <String, Object?>{
      'current': {for (final (i, k) in m.indexed) 'temperature_2m_$k': 25.0 + i},
      'daily': {
        'time': ['2026-11-29', '2026-11-30'],
        for (final (i, k) in m.indexed) ...{
          'temperature_2m_max_$k': [29.0 + i, 30.0],
          'temperature_2m_min_$k': [20.0, 20.0 + i],
          'precipitation_sum_$k': [i < 2 ? 5.0 : 0.0, i < 4 ? 2.0 + i : 0.0],
        },
      },
      'hourly': {
        'time': ['2026-11-30T13:00', '2026-11-30T14:00', '2026-11-30T15:00'],
        for (final (i, k) in m.indexed)
          'precipitation_$k': [i < 1 ? 3.0 : 0.0, i < 3 ? 1.0 : 0.0, 0.0],
      },
    };
    final s = OpenMeteoParser.parse(json,
        lat: 12.6, lng: 108, now: DateTime(2026, 11, 30, 9));
    expect(s.tempNow, 27.0);
    final d1 = s.on(DateTime(2026, 11, 29))!;
    expect(d1.tmax, 31.0);
    expect(d1.rain, 0.0);
    expect(d1.rainProb, 40);
    final d2 = s.on(DateTime(2026, 11, 30))!;
    expect(d2.tmin, 22.0);
    expect(d2.rain, 3.5); // trung vị 2,3,4,5
    expect(d2.rainProb, 80);
    // 13h: 1/5 báo mưa → bỏ; 14h: 3/5 → có mưa.
    expect(s.rainOn(DateTime(2026, 11, 30)).map((w) => w.label), ['14h–15h']);
    expect(OpenMeteoParser.agreeNeeded(5), 3);
    expect(OpenMeteoParser.agreeNeeded(3), 2);
    expect(OpenMeteoParser.agreeNeeded(1), 1);
    expect(WeatherService.url(1, 2).queryParameters['models'], m.join(','));
    expect(WeatherService.url(1, 2, multi: false).queryParameters['models'], isNull);
  });

  test('tải, ghi weather_daily, cache 40 phút, mất mạng dùng cache', () async {
    var calls = 0;
    var online = true;
    var now = DateTime(2026, 11, 30, 9);
    final client = MockClient((req) async {
      calls++;
      expect(req.url.host, 'api.open-meteo.com');
      expect(req.url.queryParameters['latitude'], '12.6670');
      if (!online) return http.Response('x', 500);
      return http.Response(jsonEncode(sample()), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    final svc = WeatherService(db: db, client: client, clock: () => now);

    final a = await svc.load(12.667, 108.05);
    expect(a!.days.length, 3);
    expect(calls, 1);
    final rows = await (db.select(db.weatherDaily)
          ..orderBy([(w) => OrderingTerm.asc(w.date)]))
        .get();
    expect(rows.map((r) => r.id), ['2026-11-29', '2026-11-30', '2026-12-01']);
    expect(rows[0].isForecast, isFalse); // hôm qua
    expect(rows[1].isForecast, isTrue); // hôm nay còn là dự báo
    expect(rows[1].rain, 6.4);
    expect(await db.select(db.outbox).get(), hasLength(3));

    now = now.add(const Duration(minutes: 20));
    await svc.load(12.667, 108.05);
    expect(calls, 1); // còn hạn → dùng cache

    now = now.add(const Duration(minutes: 30));
    online = false;
    final c = await svc.load(12.667, 108.05);
    expect(calls, 3); // nhiều mô hình lỗi → thử mô hình mặc định
    expect(c!.days.length, 3); // vẫn lỗi → bản cache cũ

    online = true;
    await db.delete(db.outbox).go();
    await svc.load(12.667, 108.05, force: true);
    expect(await db.select(db.outbox).get(), isEmpty); // số liệu không đổi
  });
}
void multiModelTests() {}
