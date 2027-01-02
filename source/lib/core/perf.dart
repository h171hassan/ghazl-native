import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// قياس سرعة فعلي: بيسجّل زمن كل طلب API (المسار + المدة) في الذاكرة وعلى الجهاز،
/// عشان نعرف أبطأ الشاشات/الطلبات بأرقام مش بتخمين.
class Perf {
  Perf._();

  static const _kKey = 'perf_samples_v1';
  static const int maxSamples = 300;

  /// مسار → (عدد، مجموع المدة، أقصى مدة)
  static final Map<String, List<int>> _agg = {};
  static final List<Map<String, dynamic>> _recent = [];

  static Future<void> record(String path, int ms) async {
    final a = _agg.putIfAbsent(path, () => [0, 0, 0]);
    a[0] += 1;
    a[1] += ms;
    if (ms > a[2]) a[2] = ms;
    _recent.insert(0, {'path': path, 'ms': ms, 'at': DateTime.now().toIso8601String()});
    if (_recent.length > maxSamples) _recent.removeRange(maxSamples, _recent.length);
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_kKey, jsonEncode(_recent));
    } catch (_) {}
  }

  static Future<void> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_kKey);
      if (raw == null || raw.isEmpty) return;
      final list = jsonDecode(raw);
      if (list is! List) return;
      _recent
        ..clear()
        ..addAll(list.whereType<Map<String, dynamic>>());
    } catch (_) {}
  }

  /// أبأطأ المسارات: متوسط المدة × عدد المرات.
  static List<({String path, int count, int avgMs, int maxMs})> slowest({int limit = 10}) {
    final rows = <({String path, int count, int avgMs, int maxMs})>[];
    _agg.forEach((path, a) {
      rows.add((path: path, count: a[0], avgMs: a[1] ~/ (a[0] == 0 ? 1 : a[0]), maxMs: a[2]));
    });
    rows.sort((x, y) => y.avgMs.compareTo(x.avgMs));
    return rows.take(limit).toList();
  }

  static List<Map<String, dynamic>> get recent => List.unmodifiable(_recent);

  static Future<void> clear() async {
    _agg.clear();
    _recent.clear();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove(_kKey);
    } catch (_) {}
  }
}
