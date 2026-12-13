import 'dart:math';

/// Sinh id ngắn, gần như duy nhất, có thứ tự theo thời gian (base36).
abstract final class IdGen {
  static final Random _rnd = Random.secure();
  static int _counter = 0;

  static String next() {
    final t = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    _counter = (_counter + 1) & 0xFFFF;
    final c = _counter.toRadixString(36).padLeft(4, '0');
    final r = _rnd.nextInt(1 << 30).toRadixString(36).padLeft(6, '0');
    return '$t$c$r';
  }
}
