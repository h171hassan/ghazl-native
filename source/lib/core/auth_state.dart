import 'package:shared_preferences/shared_preferences.dart';

/// حالة تسجيل الخروج الصريح.
///
/// القاعدة: الجلسة بتفضل مفتوحة بين فتح وقفل التطبيق (لو المستخدم ما خرجش)،
/// لكن أول ما يدوس «تسجيل الخروج» الجلسة تنتهي فعلاً — وماينفعش التطبيق
/// يدخّله تلقائيًا بالبيانات المحفوظة. البيانات المحفوظة بتفضل بس عشان
/// تتعبّى في شاشة الدخول لما يرجع يدخل بنفسه.
class AuthState {
  AuthState._();

  static const _kSignedOut = 'auth_signed_out';

  static Future<bool> isSignedOut() async {
    try {
      final sp = await SharedPreferences.getInstance();
      return sp.getBool(_kSignedOut) == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markSignedOut() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_kSignedOut, true);
    } catch (_) {}
  }

  static Future<void> clearSignedOut() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_kSignedOut, false);
    } catch (_) {}
  }
}
