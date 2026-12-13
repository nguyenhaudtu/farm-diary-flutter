import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/recipe_repository.dart';
import 'package:farm_diary/data/repositories/shift_repository.dart';
import 'package:farm_diary/data/repositories/stock_repository.dart';
import 'package:farm_diary/data/repositories/undo_repository.dart';
import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/models/stock_item.dart';
import 'package:farm_diary/domain/services/recipe_suggest.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('RecipeSuggest (thuần)', () {
    ShiftForSuggest shift(String id, int day, List<(String, double)> mix,
            {List<String> work = const ['phun_la']}) =>
        ShiftForSuggest(
          id: id,
          date: DateTime(2026, 11, day),
          workTypes: work,
          stage: GrowthStage.nuoiTrai,
          mix: [for (final m in mix) ShiftMix(itemId: m.$1, qty: m.$2)],
        );
    String name(String id) => {'a': 'Aliette', 'b': 'Humic', 'c': 'MKP'}[id]!;

    test('cùng tập mặt hàng ≥ 2 ca (khác thứ tự) → 1 gợi ý, theo ca mới nhất',
        () {
      final r = RecipeSuggest.find(
        shifts: [
          shift('1', 1, [('a', 2), ('b', 1)]),
          shift('2', 5, [('b', 1.5), ('a', 3)]),
          shift('3', 9, [('c', 1)]),
        ],
        existing: const [],
        itemName: name,
      );
      expect(r, hasLength(1));
      expect(r.single.count, 2);
      expect(r.single.kind, RecipeKind.phun);
      expect(r.single.items.map((e) => e.itemId), ['b', 'a']); // thứ tự ca ngày 5
      expect(r.single.items.first.qty, 1.5);
      expect(r.single.name, 'Phun lá · Humic + Aliette');
    });

    test('đã có công thức cùng tập → không gợi ý; 1 ca → không gợi ý', () {
      final shifts = [
        shift('1', 1, [('a', 1)], work: ['bo_phan']),
        shift('2', 2, [('a', 1)], work: ['bo_phan']),
        shift('3', 3, [('b', 1)]),
      ];
      expect(
        RecipeSuggest.find(
            shifts: shifts, existing: const [], itemName: name).single.kind,
        RecipeKind.phan,
      );
      expect(
        RecipeSuggest.find(shifts: shifts, existing: [
          {'a'}
        ], itemName: name),
        isEmpty,
      );
    });
  });

  group('RecipeRepository', () {
    late AppDatabase db;
    late UndoRepository undo;
    late StockRepository stock;
    late ShiftRepository shifts;
    late RecipeRepository recipes;
    late String a, b;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      undo = UndoRepository(db);
      stock = StockRepository(db, undo);
      shifts = ShiftRepository(db, undo, stock);
      recipes = RecipeRepository(db, undo);
      a = await stock.createItem(
          kind: StockKind.pesticide, name: 'Aliette', unit: 'gói',
          initialQty: 50, initialPrice: 1000);
      b = await stock.createItem(
          kind: StockKind.pesticide, name: 'Humic', unit: 'chai',
          initialQty: 50, initialPrice: 2000);
    });
    tearDown(() => db.close());

    RecipeFields fields({String name = 'Phun ngừa'}) => RecipeFields(
          name: ' $name ',
          kind: RecipeKind.phun,
          stage: GrowthStage.nuoiTrai,
          lines: [
            RecipeLine(itemId: a, qty: 2),
            RecipeLine(itemId: b, qty: 0.5),
          ],
          waterL: 200,
          method: 'Hòa riêng',
        );

    test('tạo / sửa thứ tự pha / nhân bản / xóa, mỗi thao tác 1 bước Hoàn tác',
        () async {
      final id = await recipes.create(fields());
      var r = await recipes.recipe(id);
      expect(r.name, 'Phun ngừa');
      expect(RecipeLine.listFrom(r.lines).map((l) => l.itemId), [a, b]);

      // Đảo thứ tự pha.
      await recipes.update(
        id,
        RecipeFields(
          name: 'Phun ngừa',
          kind: RecipeKind.phun,
          lines: [RecipeLine(itemId: b, qty: 0.5), RecipeLine(itemId: a, qty: 2)],
        ),
      );
      r = await recipes.recipe(id);
      expect(RecipeLine.listFrom(r.lines).map((l) => l.itemId), [b, a]);
      expect(r.stage, isNull);
      expect(r.method, isNull);
      await undo.undo();
      r = await recipes.recipe(id);
      expect(RecipeLine.listFrom(r.lines).map((l) => l.itemId), [a, b]);
      expect(r.waterL, 200);

      final copy = await recipes.duplicate(id);
      expect((await recipes.recipe(copy)).name, 'Phun ngừa (bản sao)');

      await recipes.delete(copy);
      expect((await recipes.recipe(copy)).deleted, isTrue);
      expect(await recipes.watchAll().first, hasLength(1));
      await undo.undo();
      expect(await recipes.watchAll().first, hasLength(2));
    });

    test('Gộp mặt hàng đổi luôn dòng công thức, giữ thứ tự', () async {
      final id = await recipes.create(fields());
      await stock.merge(fromId: a, intoId: await stock.createItem(
          kind: StockKind.pesticide, name: 'Aliette 80WG', unit: 'gói'));
      final lines = RecipeLine.listFrom((await recipes.recipe(id)).lines);
      expect(lines.map((l) => l.itemId), isNot(contains(a)));
      expect(lines.last.itemId, b);
      expect(lines.length, 2);
    });

    test('gợi ý từ lịch sử ca; lưu xong thì hết gợi ý; draftFromShift', () async {
      final day = DateTime.now().add(const Duration(days: 5));
      Future<String> shift(int offset, List<MaterialInput> mats) =>
          shifts.create(ShiftInput(
            workTypes: const [WorkType.phunLa],
            date: day.add(Duration(days: offset)),
            materials: mats,
          ));
      final s1 = await shift(0, [
        MaterialInput(itemId: a, qty: 2),
        MaterialInput(itemId: b, qty: 1),
      ]);
      await shift(1, [
        MaterialInput(itemId: a, qty: 2),
        MaterialInput(itemId: b, qty: 1),
      ]);
      await shift(2, [MaterialInput(itemId: a, qty: 1)]);

      var sug = await recipes.suggestions();
      expect(sug, hasLength(1));
      expect(sug.single.count, 2);
      expect(sug.single.kind, RecipeKind.phun);
      expect(sug.single.items.map((e) => e.itemId), [a, b]);

      final draft = (await recipes.draftFromShift(s1))!;
      expect(draft.kind, RecipeKind.phun);
      expect(draft.lines.map((l) => l.itemId), [a, b]);
      await recipes.create(draft);
      sug = await recipes.suggestions();
      expect(sug, isEmpty);

      final empty = await shifts.create(ShiftInput(
        workTypes: const [WorkType.tiaCanh],
        date: day,
      ));
      expect(await recipes.draftFromShift(empty), isNull);
    });
  });
}
