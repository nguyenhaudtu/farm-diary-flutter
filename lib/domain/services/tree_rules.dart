/// Cây theo năm trồng của một lô.
class TreeGroupInfo {
  const TreeGroupInfo(this.plantedYear, this.count);
  final int plantedYear;
  final int count;
}

class TreeCounts {
  const TreeCounts(this.mature, this.young);

  /// Cây kinh doanh (đã đủ tuổi cho trái) và cây tơ.
  final int mature;
  final int young;

  int get total => mature + young;
}

/// Phân loại cây kinh doanh / cây tơ theo tuổi để tính chi phí bình quân/cây.
abstract final class TreeRules {
  /// Sầu riêng cho trái từ năm thứ 3 sau khi trồng.
  static const defaultMatureAge = 3;

  static int age(int plantedYear, DateTime now) => now.year - plantedYear;

  /// Một lô: có khai báo theo năm trồng thì chia theo tuổi; chưa khai báo thì
  /// coi toàn bộ [plotTotal] là cây kinh doanh.
  static TreeCounts forPlot({
    required int? plotTotal,
    required List<TreeGroupInfo> groups,
    required DateTime now,
    int matureAge = defaultMatureAge,
  }) {
    if (groups.isEmpty) return TreeCounts(plotTotal ?? 0, 0);
    var mature = 0;
    var young = 0;
    for (final g in groups) {
      if (age(g.plantedYear, now) >= matureAge) {
        mature += g.count;
      } else {
        young += g.count;
      }
    }
    return TreeCounts(mature, young);
  }
}