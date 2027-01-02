import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/version.dart';
import 'notif_channel.dart';

/// «فرض آخر وضع على كل الأجهزة»: لما نسخة التطبيق تتغير، بنمسح أي حالة قديمة
/// ممكن تكون بتعطّل السلوك الجديد (بادجات، توكن قديم، إعدادات إشعارات محفوظة)،
/// وبنعيد إنشاء قنوات الإشعارات بالقيم الحالية.
Future<bool> syncAppStateVersion() async {
  try {
    final sp = await SharedPreferences.getInstance();
    final seen = sp.getString('state_version') ?? '';
    if (seen == kAppVersion) return false;
    // حالة قديمة — نمسح اللي ممكن يعطّل الإشعارات/البادج/المكالمات.
    for (final k in [
      'unread_count',
      'push_status',
    ]) {
      await sp.remove(k);
    }
    final keys = sp.getKeys().where((k) => k.startsWith('hidden_msgs_')).toList();
    for (final k in keys) {
      await sp.remove(k);
    }
    await sp.setString('state_version', kAppVersion);
    // إعادة تأكيد كل القنوات بنفس كود التهيئة — من غير مسح قناة السيرفر
    // بيبعت عليها (ghazl_messages)، لأن مسحها كان بيخلي النظام يعملها بأهمية
    // واطية والإشعار ييجي صامت.
    await ensureAllChannels();
    debugPrint('state reset for version $kAppVersion');
    return true;
  } catch (e) {
    debugPrint('state reset failed: $e');
    return false;
  }
}

/// تنظيف شامل يدوي من الإعدادات: كل الحالة المحلية غير الحساب.
Future<void> hardResetLocalState() async {
  try {
    final sp = await SharedPreferences.getInstance();
    for (final k in [
      'unread_count',
      'push_status',
      'state_version',
      'me_cache',
    ]) {
      await sp.remove(k);
    }
    final keys = sp.getKeys().where((k) => k.startsWith('hidden_msgs_')).toList();
    for (final k in keys) {
      await sp.remove(k);
    }
  } catch (_) {}
  await syncAppStateVersion();
}
