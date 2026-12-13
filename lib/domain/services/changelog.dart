/// Một mục nhật ký thay đổi: `## 2.3.0 (6)` + các dòng `- ...`.
class ChangelogEntry {
  const ChangelogEntry(this.version, this.build, this.lines);

  final String version;
  final int build;
  final List<String> lines;
}

/// Đọc `changelog.md` (trong app và `changelog.txt` trên Drive cùng định dạng).
abstract final class Changelog {
  static final _head = RegExp(r'^##\s*([^\s(]+)\s*\((\d+)\)');

  /// Mới nhất trước (theo thứ tự trong file).
  static List<ChangelogEntry> parse(String text) {
    final out = <ChangelogEntry>[];
    String? version;
    int? build;
    var lines = <String>[];
    void flush() {
      final v = version, b = build;
      if (v != null && b != null) {
        out.add(ChangelogEntry(v, b, lines));
      }
    }

    for (final raw in text.split('\n')) {
      final line = raw.trim();
      final m = _head.firstMatch(line);
      if (m != null) {
        flush();
        version = m.group(1);
        build = int.parse(m.group(2)!);
        lines = [];
      } else if (version != null && line.isNotEmpty) {
        lines.add(line.startsWith('- ') ? line.substring(2) : line);
      }
    }
    flush();
    out.sort((a, b) => b.build.compareTo(a.build));
    return out;
  }

  /// Các mục có build lớn hơn [build] và không lớn hơn [upTo].
  static List<ChangelogEntry> between(
          List<ChangelogEntry> all, int build, int upTo) =>
      [
        for (final e in all)
          if (e.build > build && e.build <= upTo) e,
      ];

  /// Nội dung dạng chữ cho hộp thoại cập nhật.
  static String toNotes(List<ChangelogEntry> entries) => entries
      .map((e) => '${e.version}\n${e.lines.map((l) => '• $l').join('\n')}')
      .join('\n\n');
}