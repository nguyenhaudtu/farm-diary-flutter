import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/guide_repository.dart';
import 'package:farm_diary/data/repositories/undo_repository.dart';
import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/services/guide_rules.dart';
import 'package:farm_diary/domain/services/today_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  GuideEntry entry(GuideAnchor? a, int? f, int? t) => GuideEntry(
        id: 'x',
        stage: GrowthStage.nuoiTrai,
        anchor: a,
        fromDay: f,
        toDay: t,
        task: 'Tỉa trái',
        suggestion: '',
      );

  group('GuideRules', () {
    const cycle = CycleStatus(plotName: 'A', daysSinceBloom: 40, fruitAge: 30);

    test('nhãn khoảng ngày', () {
      expect(GuideRules.windowLabel(entry(null, null, null)), 'Cả giai đoạn');
      expect(GuideRules.windowLabel(entry(GuideAnchor.pollination, 21, 45)),
          'Ngày 21–45 sau xổ nhụy');
      expect(GuideRules.windowLabel(entry(GuideAnchor.bloom, 90, null)),
          'Từ ngày 90 sau làm bông');
    });

    test('đang diễn ra / sắp tới trong 7 ngày', () {
      final now = entry(GuideAnchor.pollination, 21, 45); // tuổi trái 30
      final soon = entry(GuideAnchor.pollination, 35, 60);
      final far = entry(GuideAnchor.pollination, 45, 60);
      final past = entry(GuideAnchor.pollination, 0, 7);
      expect(GuideRules.activeNow(now, cycle), isTrue);
      expect(GuideRules.dueSoon(now, cycle), isTrue);
      expect(GuideRules.activeNow(soon, cycle), isFalse);
      expect(GuideRules.dueSoon(soon, cycle), isTrue);
      expect(GuideRules.dueSoon(far, cycle), isFalse);
      expect(GuideRules.dueSoon(past, cycle), isFalse);
    });

    test('không mốc hoặc chưa có chu kỳ → không đến hạn', () {
      expect(GuideRules.dueSoon(entry(null, null, null), cycle), isFalse);
      expect(
          GuideRules.dueSoon(entry(GuideAnchor.bloom, 1, 30), null), isFalse);
      const noPoll = CycleStatus(plotName: 'A', daysSinceBloom: 5);
      expect(GuideRules.dueSoon(entry(GuideAnchor.pollination, 0, 7), noPoll),
          isFalse);
    });
  });

  group('GuideRepository', () {
    late AppDatabase db;
    late UndoRepository undo;
    late GuideRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      undo = UndoRepository(db);
      repo = GuideRepository(db, undo);
    });
    tearDown(() => db.close());

    test('nạp mẫu một lần, Hoàn tác được, không nạp lại', () async {
      expect(await repo.seedIfEmpty(), GuideRules.defaults.length);
      expect(await repo.watchAll().first, hasLength(GuideRules.defaults.length));
      expect(await repo.seedIfEmpty(), 0);
    });

    test('thêm / sửa / xóa mục', () async {
      final id = await repo.create(const GuideFields(
        stage: GrowthStage.nuoiTrai,
        anchor: GuideAnchor.pollination,
        fromDay: 10,
        toDay: 20,
        task: ' Việc A ',
        suggestion: ' ',
      ));
      var list = await repo.watchAll().first;
      expect(list.single.task, 'Việc A');
      expect(list.single.suggestion, '');
      await repo.update(
          id,
          const GuideFields(
              stage: GrowthStage.vaoCom, task: 'Việc B', suggestion: 'x'));
      list = await repo.watchAll().first;
      expect(list.single.stage, GrowthStage.vaoCom);
      expect(list.single.anchor, isNull);
      expect(list.single.fromDay, isNull);
      await repo.delete(id, 'Việc B');
      expect(await repo.watchAll().first, isEmpty);
      // Đã có (đã xóa mềm) thì không nạp lại mẫu.
      expect(await repo.seedIfEmpty(), 0);
    });
  });
}
