import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// كاش بسيط لردود الـAPI: بيعرض آخر نسخة محفوظة فورًا وبعدين بيحدّث من الشبكة.
/// الغرض إن التابات تفتح فورًا بدل ما تستنى الشبكة كل مرة.
class ApiCache {
  ApiCache._();

  static const _prefix = 'api_cache_';

  /// بيرجع آخر رد محفوظ (JSON) أو null لو مفيش.
  static Future<dynamic> read(String key) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString('$_prefix$key');
      if (raw == null || raw.isEmpty) return null;
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  /// بيمسح مفتاح واحد — بعد أي تعديل بيغيّر البيانات (زي النمرة) عشان مايفضلش كاش قديم.
  static Future<void> clear(String key) async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove('$_prefix$key');
    } catch (_) {}
  }

  /// بيمسح كل الكاش — بعد تسجيل الخروج عشان بيانات حساب ما تفضلش لحساب تاني.
  static Future<void> clearEverything() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final keys = sp.getKeys().where((k) => k.startsWith(_prefix)).toList();
      for (final k in keys) {
        await sp.remove(k);
      }
    } catch (_) {}
  }

  /// بيمسح أكتر من مفتاح مرة واحدة.
  static Future<void> clearAll(List<String> keys) async {
    for (final k in keys) {
      await clear(k);
    }
  }

  /// بيحفظ الرد؛ الردود الكبيرة جدًا بتتساب (مش مشكلة، بيتبني من الشبكة).
  static Future<void> write(String key, dynamic value) async {
    try {
      final raw = jsonEncode(value);
      if (raw.length > 400000) return;
      final sp = await SharedPreferences.getInstance();
      await sp.setString('$_prefix$key', raw);
    } catch (_) {}
  }
}
