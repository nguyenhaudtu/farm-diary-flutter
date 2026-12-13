import 'package:farm_diary/domain/services/tree_rules.dart';
import 'package:farm_diary/state/settings/settings_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Tìm kiếm cài đặt không dấu', () {
    List<String> ids(String q) => [
          for (final e in SettingsSearch.filter(settingsEntries, q)) e.id,
        ];

    test('không phân biệt dấu và hoa thường', () {
      expect(ids('DONG BO'), contains('sheets'));
      expect(ids('đồng bộ'), contains('sheets'));
      expect(ids('thoi tiet'), contains('weather'));
      expect(ids('nhac'), containsAll(['dayRemind', 'water']));
    });

    test('mọi từ phải khớp; rỗng = tất cả; không khớp = rỗng', () {
      expect(ids('nhac tuoi'), ['water']);
      expect(ids('  '), settingsEntries.map((e) => e.id).toList());
      expect(ids('khong-co-gi'), isEmpty);
    });

    test('khớp cả tên tab', () {
      expect(ids('vuon'), containsAll(['plots', 'location', 'seasons']));
    });
  });

  group('Ẩn / hiện và thứ tự mục', () {
    test('mặc định theo danh mục, theo từng tab', () {
      const l = SettingsLayout();
      expect(l.arrange(SettingsTab.app).first.id, 'appearance');
      expect(l.arrange(SettingsTab.garden).map((e) => e.id).first, 'plots');
      expect(l.arrange(SettingsTab.connect).every((e) => e.tab == SettingsTab.connect),
          isTrue);
    });

    test('ẩn mục: biến mất khỏi danh sách nhưng còn trong màn tùy chỉnh', () {
      final l = const SettingsLayout().toggled('format');
      expect(l.arrange(SettingsTab.app).map((e) => e.id), isNot(contains('format')));
      expect(l.arrange(SettingsTab.app, includeHidden: true).map((e) => e.id),
          contains('format'));
      expect(l.toggled('format').hidden, isEmpty);
    });

    test('đổi thứ tự (vị trí đích đã trừ mục nhấc)', () {
      var l = const SettingsLayout();
      final before = l.arrange(SettingsTab.app).map((e) => e.id).toList();
      l = l.moved(SettingsTab.app, 0, 2); // appearance xuống vị trí 2
      final after = l.arrange(SettingsTab.app).map((e) => e.id).toList();
      expect(after[2], before[0]);
      expect(after.toSet(), before.toSet());
      // Tab khác không bị ảnh hưởng.
      expect(l.arrange(SettingsTab.garden).first.id, 'plots');
    });

    test('lưu / đọc JSON, dữ liệu hỏng → mặc định', () {
      final l = const SettingsLayout()
          .toggled('demo')
          .moved(SettingsTab.garden, 0, 3);
      final back = SettingsLayout.fromJson(l.toJson());
      expect(back.hidden, {'demo'});
      expect(back.arrange(SettingsTab.garden).map((e) => e.id).toList(),
          l.arrange(SettingsTab.garden).map((e) => e.id).toList());
      expect(SettingsLayout.fromJson('{hỏng').hidden, isEmpty);
      expect(SettingsLayout.fromJson(null).order, isEmpty);
    });

    test('mục mới thêm sau này đứng cuối tab', () {
      const l = SettingsLayout(order: {
        'app': ['demo', 'format'],
      });
      final ids = l.arrange(SettingsTab.app).map((e) => e.id).toList();
      expect(ids.take(2), ['demo', 'format']);
      expect(ids.length, 7);
    });
  });

  group('Cây kinh doanh / cây tơ', () {
    final now = DateTime(2026, 11, 30);
    test('lô chưa khai báo theo năm: toàn bộ là cây kinh doanh', () {
      final c = TreeRules.forPlot(plotTotal: 120, groups: const [], now: now);
      expect(c.mature, 120);
      expect(c.young, 0);
    });

    test('chia theo tuổi (từ năm thứ 3)', () {
      final c = TreeRules.forPlot(plotTotal: 999, now: now, groups: const [
        TreeGroupInfo(2020, 80), // 6 tuổi
        TreeGroupInfo(2023, 20), // 3 tuổi → kinh doanh
        TreeGroupInfo(2024, 30), // 2 tuổi → tơ
        TreeGroupInfo(2026, 10),
      ]);
      expect(c.mature, 100);
      expect(c.young, 40);
      expect(c.total, 140);
      final strict = TreeRules.forPlot(
          plotTotal: 0,
          now: now,
          matureAge: 5,
          groups: const [TreeGroupInfo(2023, 20), TreeGroupInfo(2020, 5)]);
      expect(strict.mature, 5);
    });
  });
}