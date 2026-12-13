import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/services/shift_naming.dart';
import 'package:farm_diary/domain/services/shift_weather.dart';
import 'package:farm_diary/domain/services/work_type_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => const WorkTypeConfig().apply());

  group('Thời tiết của ca', () {
    test('danh sách 7 lựa chọn, Mưa gồm mọi mức mưa', () {
      expect(ShiftWeather.values.map((w) => w.label), [
        'Nắng / Trời trong',
        'Có mây / Nhiều mây',
        'Âm u',
        'Mưa',
        'Giông bão',
        'Có gió',
        'Sương mù',
      ]);
      expect(ShiftWeather.rain.isRain, isTrue);
      expect(ShiftWeather.storm.isRain, isTrue);
      expect(ShiftWeather.fog.isRain, isFalse);
      expect(ShiftWeather.sunny.isRain, isFalse);
    });

    test('đọc giá trị đã lưu: nhãn, mã, chữ tự do của bản cũ', () {
      expect(ShiftWeather.parse('Mưa'), ShiftWeather.rain);
      expect(ShiftWeather.parse('mua'), ShiftWeather.rain);
      expect(ShiftWeather.parse('Mưa dầm cả ngày'), ShiftWeather.rain);
      expect(ShiftWeather.parse('mưa lớn'), ShiftWeather.rain);
      expect(ShiftWeather.parse('Giông, sấm chớp'), ShiftWeather.storm);
      expect(ShiftWeather.parse('Sương mù sáng'), ShiftWeather.fog);
      expect(ShiftWeather.parse('Nắng đẹp'), ShiftWeather.sunny);
      expect(ShiftWeather.parse('Trời trong'), ShiftWeather.sunny);
      expect(ShiftWeather.effective('nang', 12), ShiftWeather.sunny);
      expect(ShiftWeather.effective(null, 12), ShiftWeather.rain);
      expect(ShiftWeather.parse(''), isNull);
      expect(ShiftWeather.parse(null), isNull);
    });

    test('để trống thì theo Open-Meteo: mưa từ 1 mm; chọn tay thì ưu tiên', () {
      expect(ShiftWeather.effective(null, 5), ShiftWeather.rain);
      expect(ShiftWeather.effective('', 0.4), isNull);
      expect(ShiftWeather.effective(null, null), isNull);
      expect(ShiftWeather.effective('Âm u', 20), ShiftWeather.overcast);
      expect(ShiftWeather.effective('Mưa', 0), ShiftWeather.rain);
    });
  });

  group('Loại công việc tự chỉnh', () {
    test('thêm: sinh mã không dấu, không trùng; chặn nhãn trùng', () {
      var c = const WorkTypeConfig();
      c = c.add('Phun xịt cỏ');
      expect(c.custom.keys.single, 'x_phun_xit_co');
      c = c.add('Phun xịt cỏ!');
      expect(c.custom.length, 2);
      expect(c.custom.keys.toSet().length, 2);
      expect(c.hasLabel('phun xịt cỏ'), isTrue);
      expect(c.hasLabel('TƯỚI'), isTrue); // trùng loại có sẵn
      expect(c.hasLabel('Tưới', except: 'tuoi'), isFalse);
    });

    test('đổi tên có sẵn / tự thêm, ẩn, xóa, lưu & đọc JSON', () {
      var c = const WorkTypeConfig().add('Chăm cây');
      final code = c.custom.keys.single;
      c = c.rename('tuoi', 'Tưới nước').rename(code, 'Chăm sóc cây');
      c = c.toggleHidden('danh_co');
      final back = WorkTypeConfig.parse(c.toJsonString());
      expect(back.renamed['tuoi'], 'Tưới nước');
      expect(back.custom[code], 'Chăm sóc cây');
      expect(back.hidden, {'danh_co'});
      // Đổi lại đúng tên gốc = bỏ đổi tên.
      expect(back.rename('tuoi', 'Tưới').renamed, isEmpty);
      expect(back.remove(code).custom, isEmpty);
      expect(WorkTypeConfig.parse('rác').custom, isEmpty);
    });

    test('nhãn hiển thị và tên ca tự đặt dùng tên đã chỉnh', () {
      final c = const WorkTypeConfig().add('Chăm cây').rename('tuoi', 'Tưới nước');
      c.apply();
      final code = c.custom.keys.single;
      expect(WorkType.labelOf('tuoi'), 'Tưới nước');
      expect(WorkType.labelOf(code), 'Chăm cây');
      expect(WorkType.labelOf('x_viec_la'), 'Viec la');
      expect(
          ShiftNaming.autoName(
              workTypes: [WorkType.tuoi],
              extraLabels: [WorkType.labelOf(code)],
              waterMin: 20),
          'Tưới nước 20p + Chăm cây');
      expect(ShiftNaming.autoName(workTypes: const [], extraLabels: ['Chăm cây']),
          'Chăm cây');
    });
  });
}