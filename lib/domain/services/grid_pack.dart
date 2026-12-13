/// Xếp ô thông tin lên lưới (kiểu `packAll` của bản PWA): ô đặt lần lượt
/// theo thứ tự vào chỗ trống đầu tiên (trên → dưới, trái → phải) đủ chứa nó,
/// nên ô nhỏ phía sau lấp được khoảng trống phía trên.
///
/// [fill] = true: sau khi xếp, kéo giãn ô sang phải / xuống dưới vào các ô
/// lưới còn trống để mọi hàng kín và **bằng đáy** (không lồi lõm). Kích thước
/// lưu của ô không đổi — chỉ phần hiển thị giãn ra.
library;

class GridTileSpec {
  const GridTileSpec(this.id, this.w, this.h);

  final String id;
  final int w;
  final int h;
}

class GridPlacement {
  const GridPlacement(this.id, this.x, this.y, this.w, this.h);

  final String id;
  final int x;
  final int y;
  final int w;
  final int h;

  @override
  String toString() => '$id@($x,$y ${w}x$h)';
}

class GridPackResult {
  const GridPackResult(this.placements, this.rows);

  final List<GridPlacement> placements;

  /// Tổng số hàng lưới.
  final int rows;

  GridPlacement? operator [](String id) {
    for (final p in placements) {
      if (p.id == id) return p;
    }
    return null;
  }
}

GridPackResult packGrid(
  List<GridTileSpec> tiles,
  int cols, {
  bool fill = true,
}) {
  assert(cols > 0);
  final grid = <List<String?>>[];
  void ensure(int rows) {
    while (grid.length < rows) {
      grid.add(List<String?>.filled(cols, null));
    }
  }

  bool free(int x, int y, int w, int h) {
    ensure(y + h);
    for (var r = y; r < y + h; r++) {
      for (var c = x; c < x + w; c++) {
        if (grid[r][c] != null) return false;
      }
    }
    return true;
  }

  void mark(String id, int x, int y, int w, int h) {
    ensure(y + h);
    for (var r = y; r < y + h; r++) {
      for (var c = x; c < x + w; c++) {
        grid[r][c] = id;
      }
    }
  }

  final placed = <String, List<int>>{}; // id → [x, y, w, h]
  final order = <String>[];
  for (final t in tiles) {
    final w = t.w.clamp(1, cols);
    final h = t.h < 1 ? 1 : t.h;
    var done = false;
    for (var y = 0; !done; y++) {
      for (var x = 0; x + w <= cols; x++) {
        if (free(x, y, w, h)) {
          mark(t.id, x, y, w, h);
          placed[t.id] = [x, y, w, h];
          order.add(t.id);
          done = true;
          break;
        }
      }
    }
  }

  var rows = 0;
  for (final p in placed.values) {
    if (p[1] + p[3] > rows) rows = p[1] + p[3];
  }
  ensure(rows);

  if (fill && rows > 0) {
    // 1) Giãn sang phải khi cả cột bên phải (suốt chiều cao ô) trống.
    for (final id in order) {
      final p = placed[id]!;
      while (p[0] + p[2] < cols) {
        final c = p[0] + p[2];
        var ok = true;
        for (var r = p[1]; r < p[1] + p[3]; r++) {
          if (grid[r][c] != null) ok = false;
        }
        if (!ok) break;
        for (var r = p[1]; r < p[1] + p[3]; r++) {
          grid[r][c] = id;
        }
        p[2]++;
      }
    }
    // 2) Giãn xuống tới đáy lưới → mọi cột bằng đáy.
    for (final id in order) {
      final p = placed[id]!;
      while (p[1] + p[3] < rows) {
        final r = p[1] + p[3];
        var ok = true;
        for (var c = p[0]; c < p[0] + p[2]; c++) {
          if (grid[r][c] != null) ok = false;
        }
        if (!ok) break;
        for (var c = p[0]; c < p[0] + p[2]; c++) {
          grid[r][c] = id;
        }
        p[3]++;
      }
    }
  }

  return GridPackResult([
    for (final id in order)
      GridPlacement(id, placed[id]![0], placed[id]![1], placed[id]![2],
          placed[id]![3]),
  ], rows);
}

/// Ô cần đặt ở chế độ xếp tự do: [x], [y] null = chưa có vị trí lưu.
class FreeSpec {
  const FreeSpec(this.id, this.w, this.h, {this.x, this.y});

  final String id;
  final int w;
  final int h;
  final int? x;
  final int? y;
}

/// Xếp tự do: mỗi ô giữ đúng cột/hàng đã lưu, **không dồn lên, không giãn**.
/// - [first] (ô đang kéo / đang đổi cỡ) được đặt trước nên luôn giữ chỗ.
/// - Ô có vị trí đặt theo thứ tự danh sách; trùng ô khác thì trượt xuống hàng
///   trống gần nhất cùng cột.
/// - Ô chưa có vị trí đặt vào chỗ trống đầu tiên (trên → dưới, trái → phải).
/// Kết quả theo thứ tự [tiles].
GridPackResult packFree(
  List<FreeSpec> tiles,
  int cols, {
  String? first,
}) {
  assert(cols > 0);
  final grid = <List<bool>>[];
  void ensure(int rows) {
    while (grid.length < rows) {
      grid.add(List<bool>.filled(cols, false));
    }
  }

  bool free(int x, int y, int w, int h) {
    ensure(y + h);
    for (var r = y; r < y + h; r++) {
      for (var c = x; c < x + w; c++) {
        if (grid[r][c]) return false;
      }
    }
    return true;
  }

  void mark(int x, int y, int w, int h) {
    ensure(y + h);
    for (var r = y; r < y + h; r++) {
      for (var c = x; c < x + w; c++) {
        grid[r][c] = true;
      }
    }
  }

  final placed = <String, GridPlacement>{};
  final byId = {for (final t in tiles) t.id: t};

  void putAt(FreeSpec t) {
    final w = t.w.clamp(1, cols);
    final h = t.h < 1 ? 1 : t.h;
    final x = t.x!.clamp(0, cols - w);
    var y = t.y! < 0 ? 0 : t.y!;
    while (!free(x, y, w, h)) {
      y++;
    }
    mark(x, y, w, h);
    placed[t.id] = GridPlacement(t.id, x, y, w, h);
  }

  void putFirstFit(FreeSpec t) {
    final w = t.w.clamp(1, cols);
    final h = t.h < 1 ? 1 : t.h;
    for (var y = 0;; y++) {
      for (var x = 0; x + w <= cols; x++) {
        if (free(x, y, w, h)) {
          mark(x, y, w, h);
          placed[t.id] = GridPlacement(t.id, x, y, w, h);
          return;
        }
      }
    }
  }

  final head = first == null ? null : byId[first];
  if (head != null) {
    if (head.x != null && head.y != null) {
      putAt(head);
    } else {
      putFirstFit(head);
    }
  }
  for (final t in tiles) {
    if (t.id == first) continue;
    if (t.x != null && t.y != null) putAt(t);
  }
  for (final t in tiles) {
    if (t.id == first) continue;
    if (t.x == null || t.y == null) putFirstFit(t);
  }

  var rows = 0;
  for (final p in placed.values) {
    if (p.y + p.h > rows) rows = p.y + p.h;
  }
  return GridPackResult([for (final t in tiles) placed[t.id]!], rows);
}