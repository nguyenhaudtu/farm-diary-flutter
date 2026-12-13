import 'package:farm_diary/domain/services/grid_pack.dart';
import 'package:farm_diary/state/layout/dash_layout.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lưới đã kín và bằng đáy: mọi ô (x, y) đều thuộc đúng 1 ô thông tin.
void expectFull(GridPackResult r, int cols) {
  final cover = List.generate(r.rows, (_) => List.filled(cols, 0));
  for (final p in r.placements) {
    for (var y = p.y; y < p.y + p.h; y++) {
      for (var x = p.x; x < p.x + p.w; x++) {
        cover[y][x]++;
      }
    }
  }
  for (final row in cover) {
    expect(row, everyElement(1));
  }
}

void main() {
  group('Gộp bố cục đã lưu với mặc định', () {
    const defaults = [TileConf('a', 1, 1), TileConf('b', 2, 1)];

    test('chưa lưu → mặc định', () {
      expect(DashLayoutController.merge(defaults, null), defaults);
    });

    test('giữ thứ tự/cỡ đã lưu, bỏ ô lạ, nối ô mới', () {
      final out = DashLayoutController.merge(defaults, const [
        TileConf('b', 1, 2, hidden: true),
        TileConf('x', 1, 1),
      ]);
      expect(out, const [
        TileConf('b', 1, 2, hidden: true),
        TileConf('a', 1, 1),
      ]);
    });
  });

  test('xếp theo thứ tự, ô nhỏ lấp chỗ trống phía trên (dense)', () {
    final r = packGrid(const [
      GridTileSpec('a', 2, 1),
      GridTileSpec('b', 2, 2),
      GridTileSpec('c', 1, 1),
      GridTileSpec('d', 1, 1),
    ], 3, fill: false);
    expect(r['a'].toString(), 'a@(0,0 2x1)');
    expect(r['b'].toString(), 'b@(0,1 2x2)');
    // c lấp ô trống (2,0) bên phải a.
    expect(r['c'].toString(), 'c@(2,0 1x1)');
    expect(r['d'].toString(), 'd@(2,1 1x1)');
    expect(r.rows, 3);
  });

  test('ô rộng hơn số cột bị thu về số cột', () {
    final r = packGrid(const [GridTileSpec('a', 4, 1)], 2);
    expect(r['a']!.w, 2);
  });

  test('fill: kín lưới và bằng đáy', () {
    final r = packGrid(const [
      GridTileSpec('greeting', 2, 1),
      GridTileSpec('week', 2, 1),
      GridTileSpec('upcoming', 2, 3),
      GridTileSpec('stock', 2, 2),
      GridTileSpec('quick', 2, 1),
    ], 6);
    expectFull(r, 6);
    expect(r.rows, 3);
  });

  test('fill với ô 1×1 lẻ: giãn sang phải rồi xuống dưới', () {
    final r = packGrid(const [
      GridTileSpec('a', 2, 2),
      GridTileSpec('b', 1, 1),
    ], 4);
    expectFull(r, 4);
    expect(r['b']!.w, 2); // giãn sang phải hết hàng
    expect(r['b']!.h, 2); // giãn xuống bằng đáy a
  });

  test('2 cột (điện thoại): mọi ô đầy hàng', () {
    final r = packGrid(const [
      GridTileSpec('a', 1, 1),
      GridTileSpec('b', 2, 2),
      GridTileSpec('c', 1, 1),
    ], 2);
    expectFull(r, 2);
  });

  group('Xếp tự do (packFree)', () {
    test('giữ đúng vị trí đã lưu, không dồn lên', () {
      final r = packFree(const [
        FreeSpec('a', 1, 1, x: 1, y: 3),
        FreeSpec('b', 2, 1, x: 0, y: 0),
      ], 4);
      expect(r['a']!.x, 1);
      expect(r['a']!.y, 3);
      expect(r['b']!.y, 0);
      expect(r.rows, 4);
    });

    test('trùng chỗ thì ô sau trượt xuống hàng trống', () {
      final r = packFree(const [
        FreeSpec('a', 2, 2, x: 0, y: 0),
        FreeSpec('b', 1, 1, x: 1, y: 1),
      ], 4);
      expect(r['a']!.y, 0);
      expect(r['b']!.x, 1);
      expect(r['b']!.y, 2);
    });

    test('ô ưu tiên (đang kéo) giữ chỗ, ô khác bị đẩy xuống', () {
      final r = packFree(const [
        FreeSpec('a', 2, 1, x: 0, y: 0),
        FreeSpec('b', 2, 1, x: 0, y: 0),
      ], 4, first: 'b');
      expect(r['b']!.y, 0);
      expect(r['a']!.y, 1);
    });

    test('ô chưa có vị trí xếp vào chỗ trống đầu tiên', () {
      final r = packFree(const [
        FreeSpec('a', 1, 1, x: 0, y: 0),
        FreeSpec('b', 1, 1),
        FreeSpec('c', 2, 1),
      ], 2);
      expect(r['b']!.x, 1);
      expect(r['b']!.y, 0);
      expect(r['c']!.y, 1);
    });

    test('x vượt biên được kẹp trong lưới', () {
      final r = packFree(const [FreeSpec('a', 2, 1, x: 9, y: 0)], 4);
      expect(r['a']!.x, 2);
    });

    test('không có hai ô chồng nhau', () {
      final r = packFree(const [
        FreeSpec('a', 2, 2, x: 1, y: 0),
        FreeSpec('b', 2, 1, x: 0, y: 0),
        FreeSpec('c', 1, 2, x: 2, y: 1),
        FreeSpec('d', 3, 1, x: 0, y: 1),
      ], 4);
      final seen = <String>{};
      for (final p in r.placements) {
        for (var y = p.y; y < p.y + p.h; y++) {
          for (var x = p.x; x < p.x + p.w; x++) {
            expect(seen.add('$x,$y'), isTrue, reason: '${p.id} chồng ô $x,$y');
          }
        }
      }
    });
  });

  test('TileConf lưu / đọc vị trí theo số cột', () {
    const t = TileConf('a', 2, 1, pos: {6: (3, 2), 2: (0, 4)});
    final back = TileConf.fromJson(t.toJson());
    expect(back, t);
    expect(back!.pos[6], (3, 2));
  });}
