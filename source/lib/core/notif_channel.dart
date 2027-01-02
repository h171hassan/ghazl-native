import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// قناة إشعارات المكالمات: أهمية عالية + رنة + اهتزاز، عشان إشعار المكالمة
/// (اللي بيجي من فايربيز والسيرفر بيحدد `channel_id: ghazl_calls`) يظهر
/// كـheads-up على الشاشة ويشتغل على شاشة القفل.
const androidCallsChannel = AndroidNotificationChannel(
  'ghazl_calls_v2',
  'المكالمات',
  description: 'مكالمات صوتية واردة',
  importance: Importance.max,
  playSound: true,
  // نغمة رنين النظام نفسها (زي ما طلب حسن) — مش صوت مخصص.
  sound: UriAndroidNotificationSound('content://settings/system/ringtone'),
  enableVibration: true,
  showBadge: true,
);

/// القناة اللي **السيرفر بيبعت عليها فعلًا** للمكالمات (`channel_id: ghazl_calls`).
/// لازم تكون موجودة دايمًا — لو مش موجودة، أندرويد بيعملها بأهمية واطية
/// والإشعار بييجي صامت أو من غير heads-up.
const androidCallsChannelLegacy = AndroidNotificationChannel(
  'ghazl_calls',
  'المكالمات (أساسي)',
  description: 'مكالمات صوتية واردة',
  importance: Importance.max,
  playSound: true,
  sound: UriAndroidNotificationSound('content://settings/system/ringtone'),
  enableVibration: true,
  showBadge: true,
);

/// قناة الرسايل: أهمية عالية + بادج بالعدد على أيقونة التطبيق.
const androidMessagesChannel = AndroidNotificationChannel(
  'ghazl_messages',
  'الرسايل',
  description: 'رسايل ومحادثات',
  importance: Importance.high,
  playSound: true,
  enableVibration: true,
  showBadge: true,
);

/// تهيئة الإشعارات الكاملة: بتتنادى في **كل فتح** للتطبيق، وفي زرار الإصلاح
/// بنفس الكود بالظبط — عشان أول فتح بعد التحديث يبقى صح من غير أي إصلاح يدوي.
/// بتعمل كل القنوات اللي السيرفر ممكن يبعت عليها، وبتمسح بس القناة القديمة v1.
Future<void> ensureAllChannels() async {
  try {
    final plugin = FlutterLocalNotificationsPlugin();
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await plugin.initialize(settings: initSettings);
    final a = plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    // السيرفر بيبعت على قناتين بس: ghazl_messages_v2 و ghazl_calls_v3
    // (اتأكد من كود السيرفر: صفر إرسال على الأسماء القديمة).
    // فبنعمل الاتنين دول، وبنجرّب نمسح القديمة من الأجهزة مرة واحدة.
    await a?.createNotificationChannel(androidMessagesChannelV2);
    await a?.createNotificationChannel(androidCallsChannelV3);
    for (final old in ['ghazl_messages', 'ghazl_calls', 'ghazl_calls_v2']) {
      try {
        await a?.deleteNotificationChannel(channelId: old);
      } catch (_) {}
    }
  } catch (e) {
    debugPrint('channels bootstrap skipped: $e');
  }
}

/// إنشاء القناة مرة واحدة عند فتح التطبيق. لو فشلت، التطبيق بيفضل شغال
/// وفايربيز هيفتكر قناة افتراضية.
Future<void> ensureCallChannel() async {
  try {
    final plugin = FlutterLocalNotificationsPlugin();
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await plugin.initialize(settings: initSettings);
    final androidImpl =
        plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    // قنوات الإصدار الحالي بس (السيرفر بيبعت على v2/v3).
    await androidImpl?.createNotificationChannel(androidMessagesChannelV2);
    await androidImpl?.createNotificationChannel(androidCallsChannelV3);
  } catch (e) {
    debugPrint('call channel skipped: $e');
  }
}

/// قناة الرسايل الجديدة: أندرويد مابيسمحش بتغيير أهمية قناة موجودة، فلو قناة
/// ghazl_messages اتقفلت أو أهميتها وطيت عند المستخدم، دي بديل شغال.
const androidMessagesChannelV2 = AndroidNotificationChannel(
  'ghazl_messages_v2',
  'الرسايل (نسخة جديدة)',
  description: 'رسايل ومحادثات — أهمية عالية',
  importance: Importance.max,
  playSound: true,
  enableVibration: true,
  showBadge: true,
);

/// أقوى قناة متاحة للرسايل على الجهاز ده.
const androidMessagesChannelHigh = androidMessagesChannelV2;

/// قناة المكالمات v3: نغمة رنين النظام صريحة. أندرويد مابيعدّلش قناة موجودة،
/// فلو جهاز فيه قناة قديمة بنغمة مختلفة (زي «انتظار الرد») لازم قناة جديدة.
const androidCallsChannelV3 = AndroidNotificationChannel(
  'ghazl_calls_v3',
  'المكالمات (نغمة النظام)',
  description: 'مكالمات صوتية واردة — نغمة رنين النظام',
  importance: Importance.max,
  playSound: true,
  sound: UriAndroidNotificationSound('content://settings/system/ringtone'),
  enableVibration: true,
  showBadge: true,
);
