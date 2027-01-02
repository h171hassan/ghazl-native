import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// آخر الأخطاء اللي حصلت في التطبيق — عشان أي مشكلة تبقى ليها أثر مقروء
/// بدل شاشة سوداء وقفل من غير أي تفسير.
class CrashLog {
  static const _key = 'crash_log_v1';
  static const _max = 25;

  /// بيضيف خطأ للسجل (الأحدث الأول) مع نوعه والمكان اللي حصل فيه.
  static Future<void> record(Object error, StackTrace? stack, {String where = ''}) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_key);
      final list = <String>[];
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) list.addAll(decoded.map((e) => e.toString()));
      }
      final entry = jsonEncode({
        'at': DateTime.now().toIso8601String(),
        'type': error.runtimeType.toString(),
        'where': where,
        'msg': error.toString().split('\n').take(4).join(' '),
        'stack': (stack?.toString() ?? '').split('\n').take(6).join(' | '),
      });
      list.insert(0, entry);
      while (list.length > _max) {
        list.removeLast();
      }
      await sp.setString(_key, jsonEncode(list));
    } catch (_) {}
    debugPrint('CRASH[$where] $error');
  }

  static Future<List<Map<String, dynamic>>> read() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_key);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .map((e) {
            try {
              final m = jsonDecode(e.toString());
              return m is Map<String, dynamic> ? m : <String, dynamic>{};
            } catch (_) {
              return <String, dynamic>{};
            }
          })
          .where((m) => m.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> clear() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove(_key);
    } catch (_) {}
  }
}
