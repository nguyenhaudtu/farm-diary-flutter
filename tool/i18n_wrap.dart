// Công cụ một lần: bọc chuỗi tiếng Việt trong mã bằng `.tr` / `.trf([...])`.
//
//   dart run tool/i18n_wrap.dart report <file>...   (chỉ liệt kê)
//   dart run tool/i18n_wrap.dart apply  <file>...   (sửa file, ghi khóa ra
//                                                    tool/i18n_keys.txt)
//
// Bỏ qua: chuỗi raw, import/export/part, dòng chứa mẫu loại trừ bên dưới.
import 'dart:io';

final _vi = RegExp(
    r'[àáảãạăắằẳẵặâấầẩẫậèéẻẽẹêếềểễệìíỉĩịòóỏõọôốồổỗộơớờởỡợùúủũụưứừửữựỳýỷỹỵđĐÀÁẢÃẠĂẮẰẲẴẶÂẤẦẨẪẬÈÉẺẼẸÊẾỀỂỄỆÌÍỈĨỊÒÓỎÕỌÔỐỒỔỖỘƠỚỜỞỠỢÙÚỦŨỤƯỨỪỬỮỰỲÝỶỸỴ]');

/// Từ tiếng Việt không dấu hay gặp (cả chuỗi chỉ gồm từ này thì vẫn dịch).
const _plain = {'Kho', 'Ca', 'Cao', 'Thu', 'Ha', 'Lo', 'Mua', 'Nong'};

final _skipLine = RegExp(
    r"ValueKey\(|\bKey\(|heroTag|debugLabel|RegExp\(|\.split\(|case |prefs|'ui\.|'sys\.|Intl\.|DateFormat\(|NumberFormat\(|\bassert\(|\bthrow\b|print\(|[=!]= '|'\s*[=!]=|\.(contains|startsWith|endsWith|replaceAll|indexOf)\(\s*'");

class Lit {
  Lit(this.start, this.end, this.quote, this.key, this.args);
  final int start, end;
  final String quote;
  final String key;
  final List<String> args;
}

bool _ident(String c) => RegExp(r'[A-Za-z0-9_]').hasMatch(c);

/// Đọc một chuỗi bắt đầu tại [i]; trả về (end, quote, rawKey, args) hoặc null
/// nếu là raw string.
(int, String, String, List<String>)? parseString(String s, int i) {
  final raw = i > 0 &&
      s[i - 1] == 'r' &&
      (i < 2 || !_ident(s[i - 2]));
  final q = s[i];
  final triple = s.startsWith(q * 3, i);
  final quote = triple ? q * 3 : q;
  var j = i + quote.length;
  final key = StringBuffer();
  final args = <String>[];
  while (j < s.length) {
    if (s.startsWith(quote, j)) {
      j += quote.length;
      return raw ? null : (j, quote, key.toString(), args);
    }
    final c = s[j];
    if (c == '\\') {
      key.write(s.substring(j, j + 2));
      j += 2;
      continue;
    }
    if (!triple && c == '\n') return null;
    if (c == r'$' && !raw) {
      if (j + 1 < s.length && s[j + 1] == '{') {
        var d = 1;
        var k = j + 2;
        while (k < s.length && d > 0) {
          final ch = s[k];
          if (ch == "'" || ch == '"') {
            final r = parseString(s, k);
            k = r == null ? k + 1 : r.$1;
            continue;
          }
          if (ch == '{') d++;
          if (ch == '}') d--;
          k++;
        }
        args.add(s.substring(j + 2, k - 1));
        key.write('{${args.length - 1}}');
        j = k;
        continue;
      }
      final m = RegExp(r'[A-Za-z_][A-Za-z0-9_]*').matchAsPrefix(s, j + 1);
      if (m != null) {
        args.add(m.group(0)!);
        key.write('{${args.length - 1}}');
        j = m.end;
        continue;
      }
    }
    key.write(c);
    j++;
  }
  return null;
}

bool _isVi(String key) {
  final plain = key.replaceAll(RegExp(r'\{\d+\}'), '').trim();
  if (_vi.hasMatch(plain)) return true;
  return plain.split(RegExp(r'[^A-Za-z]+')).any(_plain.contains) &&
      plain.length < 40;
}

List<Lit> scan(String s) {
  final out = <Lit>[];
  var i = 0;
  while (i < s.length) {
    final c = s[i];
    if (c == '/' && i + 1 < s.length) {
      if (s[i + 1] == '/') {
        while (i < s.length && s[i] != '\n') {
          i++;
        }
        continue;
      }
      if (s[i + 1] == '*') {
        final e = s.indexOf('*/', i + 2);
        i = e < 0 ? s.length : e + 2;
        continue;
      }
    }
    if (c == "'" || c == '"') {
      final r = parseString(s, i);
      if (r == null) {
        // raw hoặc lỗi: bỏ qua cả chuỗi bằng cách tìm dấu đóng đơn giản.
        final e = s.indexOf(c, i + 1);
        i = e < 0 ? i + 1 : e + 1;
        continue;
      }
      var start = i;
      var end = r.$1;
      var key = r.$3;
      final args = [...r.$4];
      final quote = r.$2;
      // Gộp các chuỗi liền kề: 'a' 'b'
      while (quote.length == 1) {
        var k = end;
        while (k < s.length && ' \t\r\n'.contains(s[k])) {
          k++;
        }
        if (k < s.length &&
            (s[k] == "'" || s[k] == '"') &&
            !s.startsWith(s[k] * 3, k) &&
            k > end - 0) {
          final n = parseString(s, k);
          if (n == null) break;
          // đánh số lại chỗ trống của chuỗi sau
          var part = n.$3;
          for (var a = n.$4.length - 1; a >= 0; a--) {
            part = part.replaceAll('{$a}', '{${args.length + a}}');
          }
          args.addAll(n.$4);
          key += part;
          end = n.$1;
          continue;
        }
        break;
      }
      out.add(Lit(start, end, quote, key, args));
      i = end;
      continue;
    }
    i++;
  }
  return out;
}

String lineOf(String s, int pos) {
  final a = s.lastIndexOf('\n', pos) + 1;
  var b = s.indexOf('\n', pos);
  if (b < 0) b = s.length;
  return s.substring(a, b);
}

void main(List<String> args) {
  if (args.first == 'dump') {
    final all = <String>{};
    for (final path in args.skip(1)) {
      final s = File(path).readAsStringSync().replaceAll('\r\n', '\n');
      for (final l in scan(s)) {
        if (!_isVi(l.key)) continue;
        if (l.key == 'Khác') continue;
        all.add('${l.quote}${l.key}${l.quote}');
      }
    }
    File('tool/i18n_all.txt')
        .writeAsStringSync('${(all.toList()..sort()).join('\n')}\n');
    return;
  }
  final apply = args.first == 'apply';
  final keys = <String>{};
  final keyFile = File('tool/i18n_keys.txt');
  if (keyFile.existsSync()) keys.addAll(keyFile.readAsLinesSync());
  for (final path in args.skip(1)) {
    final f = File(path);
    var s = f.readAsStringSync().replaceAll('\r\n', '\n');
    final lits = scan(s).where((l) {
      if (!_isVi(l.key)) return false;
      if (l.key == 'Khác') return false;
      final line = lineOf(s, l.start).trimLeft();
      if (line.startsWith('import ') ||
          line.startsWith('export ') ||
          line.startsWith('part ')) {
        return false;
      }
      if (_skipLine.hasMatch(lineOf(s, l.start))) {
        stdout.writeln('SKIP $path: ${line.trim()}');
        return false;
      }
      // đã bọc rồi
      final after = s.substring(l.end, (l.end + 6).clamp(0, s.length));
      if (after.startsWith('.tr')) return false;
      return true;
    }).toList();
    for (final l in lits.reversed) {
      keys.add('${l.quote}${l.key}${l.quote}');
      final lit = '${l.quote}${l.key}${l.quote}';
      final rep = l.args.isEmpty
          ? '$lit.tr'
          : '$lit.trf([${l.args.join(', ')}])';
      if (apply) s = s.replaceRange(l.start, l.end, rep);
    }
    stdout.writeln('$path: ${lits.length}');
    if (apply) f.writeAsStringSync(s);
  }
  if (apply) {
    keyFile.writeAsStringSync('${(keys.toList()..sort()).join('\n')}\n');
  }
}
