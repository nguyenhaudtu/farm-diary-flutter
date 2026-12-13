// Sau khi bọc `.tr`: gỡ `const` ngoài cùng bao quanh các vị trí analyzer báo
// lỗi (const_eval_extension_method...). Đọc kết quả `flutter analyze` ở file
// tool/analyze.txt.
import 'dart:io';

int skipString(String s, int i) {
  final q = s[i];
  final raw = i > 0 && s[i - 1] == 'r' && (i < 2 || !RegExp(r'\w').hasMatch(s[i - 2]));
  final triple = s.startsWith(q * 3, i);
  final quote = triple ? q * 3 : q;
  var j = i + quote.length;
  while (j < s.length) {
    if (s.startsWith(quote, j)) return j + quote.length;
    if (s[j] == '\\' && !raw) {
      j += 2;
      continue;
    }
    if (!raw && s[j] == r'$' && j + 1 < s.length && s[j + 1] == '{') {
      var d = 1;
      var k = j + 2;
      while (k < s.length && d > 0) {
        final c = s[k];
        if (c == "'" || c == '"') {
          k = skipString(s, k);
          continue;
        }
        if (c == '{') d++;
        if (c == '}') d--;
        k++;
      }
      j = k;
      continue;
    }
    j++;
  }
  return s.length;
}

/// Vị trí từ khóa `const` đứng ngay trước ngoặc mở ở [open], hoặc -1.
int constBefore(String s, int open) {
  var k = open - 1;
  while (k >= 0 && ' \t\n'.contains(s[k])) {
    k--;
  }
  if (k >= 0 && s[k] == '>') {
    var d = 0;
    while (k >= 0) {
      if (s[k] == '>') d++;
      if (s[k] == '<') {
        d--;
        if (d == 0) {
          k--;
          break;
        }
      }
      k--;
    }
    while (k >= 0 && ' \t\n'.contains(s[k])) {
      k--;
    }
  }
  bool isConstAt(int e) =>
      e >= 4 &&
      s.substring(e - 4, e + 1) == 'const' &&
      (e - 5 < 0 || !RegExp(r'\w').hasMatch(s[e - 5]));
  if (isConstAt(k)) return k - 4;
  while (k >= 0 && RegExp(r'[\w.]').hasMatch(s[k])) {
    k--;
  }
  while (k >= 0 && ' \t\n'.contains(s[k])) {
    k--;
  }
  if (k >= 4 && s.substring(k - 4, k + 1) == 'const') {
    if (k - 5 < 0 || !RegExp(r'\w').hasMatch(s[k - 5])) return k - 4;
  }
  return -1;
}

void main() {
  final lines = File('tool/analyze.txt').readAsLinesSync();
  final byFile = <String, List<(int, int)>>{};
  final re = RegExp(r'^\s+error - .* - (lib[^:]+):(\d+):(\d+) - (\w+)');
  for (final l in lines) {
    final m = re.firstMatch(l);
    if (m == null) continue;
    byFile.putIfAbsent(m.group(1)!.replaceAll('\\', '/'), () => []).add(
        (int.parse(m.group(2)!), int.parse(m.group(3)!)));
  }
  var removed = 0, manual = 0;
  for (final e in byFile.entries) {
    var s = File(e.key).readAsStringSync().replaceAll('\r\n', '\n');
    final lineStarts = <int>[0];
    for (var i = 0; i < s.length; i++) {
      if (s[i] == '\n') lineStarts.add(i + 1);
    }
    // Duyệt xuôi, dựng ngăn xếp ngoặc kèm vị trí const.
    final stack = <(int, int)>[]; // (open, constPos)
    final spans = <(int, int, int)>[]; // (open, close, constPos)
    var i = 0;
    while (i < s.length) {
      final c = s[i];
      if (c == '/' && i + 1 < s.length && s[i + 1] == '/') {
        while (i < s.length && s[i] != '\n') {
          i++;
        }
        continue;
      }
      if (c == '/' && i + 1 < s.length && s[i + 1] == '*') {
        final x = s.indexOf('*/', i + 2);
        i = x < 0 ? s.length : x + 2;
        continue;
      }
      if (c == "'" || c == '"') {
        i = skipString(s, i);
        continue;
      }
      if ('([{'.contains(c)) {
        stack.add((i, constBefore(s, i)));
      } else if (')]}'.contains(c) && stack.isNotEmpty) {
        final (o, cp) = stack.removeLast();
        spans.add((o, i, cp));
      }
      i++;
    }
    final kill = <int>{};
    final unwrap = <(int, int)>[];
    for (final (line, col) in e.value) {
      final pos = lineStarts[line - 1] + col - 1;
      final enclosing = spans
          .where((x) => x.$1 < pos && pos < x.$2 && x.$3 >= 0)
          .toList()
        ..sort((a, b) => a.$3.compareTo(b.$3));
      if (enclosing.isEmpty) {
        // Không có const bao quanh (vd. tham số enum): bỏ .tr / .trf ở vị trí lỗi.
        if (pos < s.length && (s[pos] == "'" || s[pos] == '"')) {
          final end = skipString(s, pos);
          final m = RegExp(r'^\.trf?\(\[[^\]]*\]\)|^\.tr\b').firstMatch(s.substring(end));
          if (m != null) {
            unwrap.add((end, m.group(0)!.length));
            continue;
          }
        }
        manual++;
        stdout.writeln('MANUAL ${e.key}:$line:$col');
        continue;
      }
      kill.add(enclosing.first.$3);
    }
    for (final u in (unwrap.toList()..sort((a, b) => a.$1.compareTo(b.$1))).reversed) {
      s = s.replaceRange(u.$1, u.$1 + u.$2, '');
      removed++;
    }
    for (final p in (kill.toList()..sort()).reversed) {
      s = s.replaceRange(p, p + 6, ''); // "const "
      removed++;
    }
    File(e.key).writeAsStringSync(s);
  }
  stdout.writeln('removed=$removed manual=$manual');
}
