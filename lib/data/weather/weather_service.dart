import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;

import '../local/app_database.dart';
import '../repositories/settings_repository.dart';
import '../sync/sync_codec.dart';

/// Dự báo một ngày.
class WeatherDay {
  const WeatherDay({
    required this.date,
    this.tmin,
    this.tmax,
    this.tmean,
    this.rain,
    this.rainProb,
    this.uv,
    this.sunrise,
    this.sunset,
  });

  final DateTime date;
  final double? tmin;
  final double? tmax;
  final double? tmean;

  /// Tổng lượng mưa (mm).
  final double? rain;

  /// Xác suất mưa cao nhất trong ngày (%).
  final int? rainProb;
  final double? uv;
  final DateTime? sunrise;
  final DateTime? sunset;

  Map<String, Object?> toJson() => {
        'date': SyncCodec.ymd(date),
        'tmin': tmin,
        'tmax': tmax,
        'tmean': tmean,
        'rain': rain,
        'rainProb': rainProb,
        'uv': uv,
        'sunrise': sunrise?.toIso8601String(),
        'sunset': sunset?.toIso8601String(),
      };

  factory WeatherDay.fromJson(Map<String, Object?> j) => WeatherDay(
        date: DateTime.parse('${j['date']}'),
        tmin: (j['tmin'] as num?)?.toDouble(),
        tmax: (j['tmax'] as num?)?.toDouble(),
        tmean: (j['tmean'] as num?)?.toDouble(),
        rain: (j['rain'] as num?)?.toDouble(),
        rainProb: (j['rainProb'] as num?)?.toInt(),
        uv: (j['uv'] as num?)?.toDouble(),
        sunrise: DateTime.tryParse('${j['sunrise'] ?? ''}'),
        sunset: DateTime.tryParse('${j['sunset'] ?? ''}'),
      );
}

/// Khung giờ có mưa trong ngày.
class RainWindow {
  const RainWindow(this.fromHour, this.toHour, this.mm, this.prob);

  /// Giờ bắt đầu và giờ kết thúc (không gồm), 0–24.
  final int fromHour;
  final int toHour;
  final double mm;
  final int prob;

  String get label => '${fromHour.toString().padLeft(2, '0')}h–'
      '${toHour.toString().padLeft(2, '0')}h';

  Map<String, Object?> toJson() =>
      {'from': fromHour, 'to': toHour, 'mm': mm, 'prob': prob};

  factory RainWindow.fromJson(Map<String, Object?> j) => RainWindow(
        (j['from'] as num).toInt(),
        (j['to'] as num).toInt(),
        (j['mm'] as num).toDouble(),
        (j['prob'] as num).toInt(),
      );
}

/// Dữ liệu Open-Meteo đã đọc, lưu cache cục bộ.
class WeatherSnapshot {
  const WeatherSnapshot({
    required this.fetchedAt,
    required this.lat,
    required this.lng,
    this.tempNow,
    this.days = const [],
    this.rainWindows = const {},
  });

  final DateTime fetchedAt;
  final double lat;
  final double lng;
  final double? tempNow;
  final List<WeatherDay> days;

  /// Khung giờ mưa theo ngày (`YYYY-MM-DD`).
  final Map<String, List<RainWindow>> rainWindows;

  WeatherDay? on(DateTime d) {
    final key = SyncCodec.ymd(d);
    for (final x in days) {
      if (SyncCodec.ymd(x.date) == key) return x;
    }
    return null;
  }

  List<RainWindow> rainOn(DateTime d) =>
      rainWindows[SyncCodec.ymd(d)] ?? const [];

  Map<String, Object?> toJson() => {
        'at': fetchedAt.toIso8601String(),
        'lat': lat,
        'lng': lng,
        'now': tempNow,
        'days': [for (final d in days) d.toJson()],
        'rain': {
          for (final e in rainWindows.entries)
            e.key: [for (final w in e.value) w.toJson()],
        },
      };

  static WeatherSnapshot? fromJson(Object? raw) {
    if (raw is! Map) return null;
    try {
      final j = raw.cast<String, Object?>();
      return WeatherSnapshot(
        fetchedAt: DateTime.parse('${j['at']}'),
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        tempNow: (j['now'] as num?)?.toDouble(),
        days: [
          for (final d in (j['days'] as List))
            WeatherDay.fromJson((d as Map).cast<String, Object?>()),
        ],
        rainWindows: {
          for (final e in (j['rain'] as Map).entries)
            '${e.key}': [
              for (final w in (e.value as List))
                RainWindow.fromJson((w as Map).cast<String, Object?>()),
            ],
        },
      );
    } catch (_) {
      return null;
    }
  }
}

/// Đọc phản hồi Open-Meteo, một mô hình hoặc nhiều mô hình (`models=`).
///
/// Nhiều mô hình: mỗi biến có một cột riêng theo mô hình (vd.
/// `temperature_2m_max_gfs_seamless`). Nhiệt độ, UV lấy **trung vị**; mưa chỉ
/// tính khi **đa số mô hình cùng báo** (5 mô hình: 3; 3–4 mô hình: 2), lượng
/// mưa là trung vị của các mô hình báo mưa. Xác suất mưa: trung vị cột xác
/// suất nếu có, không thì tỉ lệ mô hình báo mưa.
abstract final class OpenMeteoParser {
  /// Ngưỡng coi một giờ là có mưa.
  static const rainMm = 0.1;
  static const rainProb = 50;

  /// Ngưỡng coi một ngày là có mưa (mm, theo từng mô hình).
  static const rainDayMm = 0.5;

  /// Các mô hình gộp lại (đều miễn phí, không cần khóa).
  static const models = [
    'ecmwf_ifs025',
    'gfs_seamless',
    'icon_seamless',
    'gem_seamless',
    'jma_seamless',
  ];

  /// Số mô hình phải cùng báo mưa khi có [n] mô hình có số liệu.
  static int agreeNeeded(int n) => n <= 1 ? 1 : (n / 2).ceil();

  static double? median(Iterable<double> xs) {
    final l = xs.toList()..sort();
    if (l.isEmpty) return null;
    final m = l.length ~/ 2;
    return l.length.isOdd ? l[m] : (l[m - 1] + l[m]) / 2;
  }

  /// Các cột của biến [base]: cột không hậu tố + cột theo từng mô hình.
  static List<List<Object?>> _cols(Map<String, Object?> sec, String base) => [
        for (final e in sec.entries)
          if (e.key == base ||
              (e.key.startsWith('${base}_') &&
                  models.contains(e.key.substring(base.length + 1))))
            if (e.value is List) (e.value as List).cast<Object?>(),
      ];

  static List<double> _at(List<List<Object?>> cols, int i) => [
        for (final c in cols)
          if (i < c.length && c[i] is num) (c[i] as num).toDouble(),
      ];

  /// Lượng mưa đã gộp + xác suất từ các giá trị của từng mô hình.
  static (double mm, int prob, bool wet) _rain(
      List<double> mm, List<double> probs, double wetAt) {
    if (mm.isEmpty) return (0, 0, false);
    final wetVals = [for (final v in mm) if (v >= wetAt) v];
    final wet = wetVals.length >= agreeNeeded(mm.length);
    final amount = wet ? median(wetVals)! : median(mm)!;
    final prob = probs.isNotEmpty
        ? median(probs)!.round()
        : (wetVals.length * 100 / mm.length).round();
    return (amount, prob, wet);
  }

  static WeatherSnapshot parse(
    Map<String, Object?> json, {
    required double lat,
    required double lng,
    required DateTime now,
  }) {
    final daily = (json['daily'] as Map?)?.cast<String, Object?>() ?? {};
    final times = (daily['time'] as List?) ?? const [];
    double? med(String k, int i) => median(_at(_cols(daily, k), i));
    DateTime? firstTime(String k, int i) {
      for (final c in _cols(daily, k)) {
        final t = i < c.length ? DateTime.tryParse('${c[i] ?? ''}') : null;
        if (t != null) return t;
      }
      return null;
    }

    final rainCols = _cols(daily, 'precipitation_sum');
    final probCols = _cols(daily, 'precipitation_probability_max');
    final days = [
      for (var i = 0; i < times.length; i++)
        () {
          final mm = _at(rainCols, i);
          final (amount, prob, _) = _rain(mm, _at(probCols, i), rainDayMm);
          return WeatherDay(
            date: DateTime.parse('${times[i]}'),
            tmin: med('temperature_2m_min', i),
            tmax: med('temperature_2m_max', i),
            tmean: med('temperature_2m_mean', i),
            rain: mm.isEmpty ? null : double.parse(amount.toStringAsFixed(1)),
            rainProb: mm.isEmpty && _at(probCols, i).isEmpty ? null : prob,
            uv: med('uv_index_max', i),
            sunrise: firstTime('sunrise', i),
            sunset: firstTime('sunset', i),
          );
        }(),
    ];

    // Khung giờ mưa: gộp các giờ liên tiếp có mưa (đa số mô hình đồng ý).
    final hourly = (json['hourly'] as Map?)?.cast<String, Object?>() ?? {};
    final ht = (hourly['time'] as List?) ?? const [];
    final hp = _cols(hourly, 'precipitation');
    final hpr = _cols(hourly, 'precipitation_probability');
    final windows = <String, List<RainWindow>>{};
    String? day;
    int? start;
    var mm = 0.0;
    var prob = 0;
    void close(int endHour) {
      if (day != null && start != null) {
        (windows[day] ??= []).add(RainWindow(start!, endHour, mm, prob));
      }
      start = null;
      mm = 0;
      prob = 0;
    }

    for (var i = 0; i < ht.length; i++) {
      final t = DateTime.tryParse('${ht[i]}');
      if (t == null) continue;
      final key = SyncCodec.ymd(t);
      if (key != day) {
        close(24);
        day = key;
      }
      final probs = _at(hpr, i);
      final (p, pr, wet) = _rain(_at(hp, i), probs, rainMm);
      if (wet || (probs.isNotEmpty && pr >= rainProb && p > 0)) {
        start ??= t.hour;
        mm += p;
        if (pr > prob) prob = pr;
      } else {
        close(t.hour);
      }
    }
    close(24);

    final current = (json['current'] as Map?)?.cast<String, Object?>() ?? {};
    final nowTemps = [
      for (final e in current.entries)
        if ((e.key == 'temperature_2m' ||
                (e.key.startsWith('temperature_2m_') &&
                    models.contains(e.key.substring(15)))) &&
            e.value is num)
          (e.value as num).toDouble(),
    ];

    return WeatherSnapshot(
      fetchedAt: now,
      lat: lat,
      lng: lng,
      tempNow: median(nowTemps),
      days: days,
      rainWindows: windows,
    );
  }
}

/// Lấy thời tiết Open-Meteo theo tọa độ vườn, cache cục bộ 40 phút (dùng
/// khi mất mạng) và ghi `weather_daily` (hôm qua + 7 ngày tới).
class WeatherService {
  WeatherService({
    required this.db,
    http.Client? client,
    DateTime Function()? clock,
  })  : _client = client ?? http.Client(),
        _clock = clock ?? DateTime.now;

  final AppDatabase db;
  final http.Client _client;
  final DateTime Function() _clock;

  static const kCache = 'sys.weather.cache';
  static const ttl = Duration(minutes: 40);
  /// Cùng nhãn với trigger thời tiết của Code12.gs (	ay = nhập tay, không bị ghi đè).
  static const source = 'auto';

  late final _settings = SettingsRepository(db);

  /// Bản cache gần nhất (kể cả đã cũ), null nếu chưa có.
  Future<WeatherSnapshot?> cached() async =>
      WeatherSnapshot.fromJson(await _settings.get<Map<String, dynamic>>(kCache));

  bool isFresh(WeatherSnapshot? s, double lat, double lng) =>
      s != null &&
      (s.lat - lat).abs() < 0.01 &&
      (s.lng - lng).abs() < 0.01 &&
      _clock().difference(s.fetchedAt) < ttl;

  /// [multi] = gộp nhiều mô hình ([OpenMeteoParser.models]); false = mô hình
  /// mặc định của Open-Meteo (dùng khi gọi nhiều mô hình lỗi).
  static Uri url(double lat, double lng, {bool multi = true}) =>
      Uri.https('api.open-meteo.com', '/v1/forecast', {
        if (multi) 'models': OpenMeteoParser.models.join(','),
        'latitude': lat.toStringAsFixed(4),
        'longitude': lng.toStringAsFixed(4),
        'current': 'temperature_2m',
        'daily': 'temperature_2m_max,temperature_2m_min,temperature_2m_mean,'
            'precipitation_sum,precipitation_probability_max,uv_index_max,'
            'sunrise,sunset',
        'hourly': 'precipitation,precipitation_probability',
        'timezone': 'Asia/Bangkok',
        'past_days': '1',
        'forecast_days': '7',
      });

  /// Trả bản mới nhất: cache còn hạn, hoặc tải mới ([force] bỏ qua hạn).
  /// Lỗi mạng → trả cache cũ (có thể null).
  Future<WeatherSnapshot?> load(double lat, double lng,
      {bool force = false}) async {
    final old = await cached();
    if (!force && isFresh(old, lat, lng)) return old;
    try {
      var res =
          await _client.get(url(lat, lng)).timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        res = await _client
            .get(url(lat, lng, multi: false))
            .timeout(const Duration(seconds: 20));
      }
      if (res.statusCode != 200) return old;
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map;
      final snap = OpenMeteoParser.parse(json.cast<String, Object?>(),
          lat: lat, lng: lng, now: _clock());
      await _settings.set(kCache, snap.toJson());
      await _saveDaily(snap);
      return snap;
    } on Object {
      return old;
    }
  }

  /// Ghi `weather_daily` (id = ngày); chỉ đẩy lên Sheets khi số liệu đổi.
  Future<void> _saveDaily(WeatherSnapshot s) async {
    final today = DateTime(_clock().year, _clock().month, _clock().day);
    for (final d in s.days) {
      final id = SyncCodec.ymd(d.date);
      final day = DateTime(d.date.year, d.date.month, d.date.day);
      final forecast = day.isAfter(today) || day == today;
      final old = await (db.select(db.weatherDaily)
            ..where((w) => w.id.equals(id)))
          .getSingleOrNull();
      if (old?.source == 'tay') continue;
      final same = old != null &&
          !old.deleted &&
          old.tmin == d.tmin &&
          old.tmax == d.tmax &&
          old.tmean == d.tmean &&
          old.rain == d.rain &&
          old.isForecast == forecast;
      if (same) continue;
      await db.transaction(() async {
        await db.into(db.weatherDaily).insertOnConflictUpdate(
              WeatherDailyCompanion.insert(
                id: id,
                date: day,
                tmin: Value(d.tmin),
                tmax: Value(d.tmax),
                tmean: Value(d.tmean),
                rain: Value(d.rain),
                source: const Value(source),
                isForecast: Value(forecast),
                updatedAt: Value(_clock()),
                syncedAt: const Value(null),
                deleted: const Value(false),
              ),
            );
        await db.into(db.outbox).insert(
              OutboxCompanion.insert(targetTable: 'weather_daily', rowId: id),
              mode: InsertMode.insertOrReplace,
            );
      });
    }
  }
}
