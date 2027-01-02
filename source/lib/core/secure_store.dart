import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// حفظ بيانات الدخول في تخزين آمن (Keystore على أندرويد) — بموافقة المستخدم فقط.
class SecureStore {
  static const _s = FlutterSecureStorage();

  static const _kEmail = 'login_email';
  static const _kPass = 'login_pass';
  static const _kRemember = 'login_remember';

  static Future<bool> rememberEnabled() async {
    try {
      return (await _s.read(key: _kRemember)) == '1';
    } catch (_) {
      return false;
    }
  }

  static Future<void> save(String email, String password) async {
    try {
      await _s.write(key: _kEmail, value: email);
      await _s.write(key: _kPass, value: password);
      await _s.write(key: _kRemember, value: '1');
    } catch (_) {}
  }

  static Future<({String email, String password})?> load() async {
    try {
      if ((await _s.read(key: _kRemember)) != '1') return null;
      final e = await _s.read(key: _kEmail);
      final p = await _s.read(key: _kPass);
      if (e == null || e.isEmpty || p == null || p.isEmpty) return null;
      return (email: e, password: p);
    } catch (_) {
      return null;
    }
  }

  static Future<void> setRemember(bool v) async {
    try {
      await _s.write(key: _kRemember, value: v ? '1' : '0');
      if (!v) {
        await _s.delete(key: _kEmail);
        await _s.delete(key: _kPass);
      }
    } catch (_) {}
  }

  static Future<void> clear() async {
    try {
      await _s.delete(key: _kEmail);
      await _s.delete(key: _kPass);
      await _s.delete(key: _kRemember);
    } catch (_) {}
  }
}
