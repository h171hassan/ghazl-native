import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color, DartPluginRegistrant;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_callkit_incoming/entities/call_kit_params.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'notif_channel.dart';

/// تسجيل توكن FCM على السيرفر عشان الإشعارات والمكالمات توصل والتطبيق مقفول.
/// بيتنادى بعد كل دخول ناجح؛ لو الإشعارات مش متاحة بيسيب التطبيق شغال عادي.
String? _lastToken;
/// نسخة التطبيق بتيجي من الـworkflow عبر --dart-define=APP_VERSION.
const _appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '');
bool _listening = false;

/// هل التوكن ده مسجل فعليًا عند السيرفر؟ بنقارن آخر ١٦ حرف من /push/status.
Future<bool> _registeredOnServer(ApiClient api, String token) async {
  try {
    final raw = await api.get('/push/status');
    if (raw is! Map) return false;
    final tail = token.length <= 16 ? token : token.substring(token.length - 16);
    final srv = '${raw['registered_tail16'] ?? ''}'.trim();
    if (srv.isEmpty) return false;
    return srv == tail || srv.endsWith(tail.substring(tail.length - 8));
  } catch (_) {
    return false;
  }
}

/// نتيجة آخر محاولة تسجيل — بتظهر في شاشة «حالة الإشعارات».
class PushStatus {
  const PushStatus({
    this.supported = true,
    this.permission = 'unknown',
    this.token = '',
    this.registered = false,
    this.lastError = '',
    this.lastAt = '',
    this.serverNote = '',
  });

  final bool supported;
  final String permission;
  final String token;
  final bool registered;
  final String lastError;
  final String lastAt;
  /// ملاحظة من السيرفر (زي تنبيه داخلي) من غير ما تعني إن التسجيل فشل.
  final String serverNote;

  PushStatus copyWith({
    bool? supported,
    String? permission,
    String? token,
    bool? registered,
    String? lastError,
    String? lastAt,
    String? serverNote,
  }) =>
      PushStatus(
        supported: supported ?? this.supported,
        permission: permission ?? this.permission,
        token: token ?? this.token,
        registered: registered ?? this.registered,
        lastError: lastError ?? this.lastError,
        lastAt: lastAt ?? this.lastAt,
        serverNote: serverNote ?? this.serverNote,
      );

  Map<String, dynamic> toJson() => {
        'supported': supported,
        'permission': permission,
        'token': token,
        'registered': registered,
        'lastError': lastError,
        'lastAt': lastAt,
      };

  static PushStatus fromJson(Map<String, dynamic> j) => PushStatus(
        supported: j['supported'] != false,
        permission: '${j['permission'] ?? 'unknown'}',
        token: '${j['token'] ?? ''}',
        registered: j['registered'] == true,
        lastError: '${j['lastError'] ?? ''}',
        lastAt: '${j['lastAt'] ?? ''}',
      );
}

PushStatus _status = const PushStatus();
PushStatus get pushStatus => _status;

/// وصف عربي مختصر لحالة صلاحية الإشعارات.
String pushPermissionLabel(String p) {
  switch (p) {
    case 'authorized':
      return 'مسموح';
    case 'denied':
      return 'مرفوض من إعدادات الجهاز';
    case 'provisional':
      return 'مسموح مؤقتًا';
    case 'notDetermined':
      return 'لسه ما اتسألش';
    case 'not_applicable':
      return 'مش مدعوم على النظام ده';
    default:
      return p;
  }
}

Future<void> _saveStatus() async {
  try {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('push_status', jsonEncode(_status.toJson()));
  } catch (_) {}
}

/// بيقرا آخر حالة محفوظة (عشان الشاشة تفتح ببيانات حتى قبل أي محاولة جديدة).
Future<PushStatus> loadPushStatus() async {
  try {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString('push_status');
    if (raw != null && raw.isNotEmpty) {
      final j = jsonDecode(raw);
      if (j is Map<String, dynamic>) _status = PushStatus.fromJson(j);
    }
  } catch (_) {}
  return _status;
}

Future<PushStatus> registerPush(ApiClient api, {bool force = false}) async {
  if (!(Platform.isAndroid || Platform.isIOS)) {
    _status = const PushStatus(supported: false, permission: 'not_applicable');
    await _saveStatus();
    return _status;
  }
  try {
    // كل مسار تسجيل بيضمن القنوات الأول — الأول فتح والإصلاح بنفس الكود.
    await ensureAllChannels();
    final m = FirebaseMessaging.instance;
    String perm = _status.permission;
    try {
      final s = await m.getNotificationSettings();
      perm = s.authorizationStatus.name;
    } catch (_) {}
    // لو الإذن لسه ما اتاخدش أو اترفض: بنسأل تاني (بيفتح إعدادات النظام لو محتاج).
    if (force || perm == 'notDetermined' || perm == 'denied') {
      try {
        final s = await m.requestPermission(alert: true, badge: true, sound: true);
        perm = s.authorizationStatus.name;
      } catch (_) {}
    }
    try {
      await m.setForegroundNotificationPresentationOptions(alert: true, badge: true, sound: true);
    } catch (_) {}
    final token = await m.getToken();
    if (token == null || token.isEmpty) {
      _status = _status.copyWith(
        permission: perm,
        registered: false,
        lastError: 'مفيش توكن من فايربيز — غالبًا خدمات جوجل بلاي مش متاحة أو الإشعارات مرفوضة',
        lastAt: DateTime.now().toIso8601String(),
      );
      await _saveStatus();
      return _status;
    }
    // بنبعت التوكن للسيرفر كل مرة — مش بس لما يتغير محليًا. فايربيز بيجدد
    // التوكن من غير ما يبلغنا، والشرط القديم كان بيخلي التوكن الجديد عمره
    // ما يوصل للسيرفر والجهاز يفضل صامت.
    final res = await api.post('/push/fcm', body: {
      'token': token,
      'platform': Platform.operatingSystem,
      if (_appVersion.isNotEmpty) 'app_version': _appVersion,
    });
    final err = res is Map ? '${res['error'] ?? ''}' : '';
    // السيرفر بيرد 200 ومعاها {"error":"internal"} أحيانًا وهو مسجل التوكن
    // فعلًا. فبدل ما نعلن فشل على كلمة عامة، بنسأل /push/status:
    // لو توكننا موجود عنده يبقى مسجل، والكلمة تتخزن كملاحظة مش كخطأ.
    final confirmed = await _registeredOnServer(api, token);
    _lastToken = token;
    _status = PushStatus(
      supported: true,
      permission: perm,
      token: token,
      registered: confirmed,
      lastError: confirmed ? '' : (err.isEmpty ? 'السيرفر ما أكدش تسجيل التوكن' : err),
      lastAt: DateTime.now().toIso8601String(),
      serverNote: (confirmed && err.isNotEmpty) ? 'السيرفر رجّع تنبيه داخلي ($err) بس التوكن مسجل' : '',
    );
    debugPrint('push token registered=$confirmed err=$err');
    await _saveStatus();
    if (!_listening) {
      _listening = true;
      m.onTokenRefresh.listen((t) async {
        if (t == _lastToken) return;
        try {
          await api.post('/push/fcm', body: {
            'token': t,
            'platform': Platform.operatingSystem,
            if (_appVersion.isNotEmpty) 'app_version': _appVersion,
          });
          _lastToken = t;
          _status = _status.copyWith(token: t, registered: true, lastError: '', lastAt: DateTime.now().toIso8601String());
          await _saveStatus();
        } catch (e) {
          _status = _status.copyWith(registered: false, lastError: 'تجديد التوكن فشل: $e');
          await _saveStatus();
          debugPrint('push refresh failed: $e');
        }
      });
    }
    return _status;
  } catch (e) {
    // الفشل بيتسجل ويتعرض في شاشة الحالة — مش بيتخفي.
    _status = _status.copyWith(
      registered: false,
      lastError: 'تسجيل الإشعارات فشل: $e',
      lastAt: DateTime.now().toIso8601String(),
    );
    await _saveStatus();
    debugPrint('push register failed: $e');
    return _status;
  }
}

/// تنبيه تجريبي من السيرفر — بيتأكد إن الإشعار بيوصل فعلًا للجهاز.
Future<String> sendTestPush(ApiClient api) async {
  try {
    final r = await api.post('/push/test');
    final err = r is Map ? '${r['error'] ?? ''}' : '';
    if (err.isNotEmpty) return 'السيرفر رفض التنبيه: $err';
    final bits = <String>[];
    if (r is Map) {
      for (final k in ['devices', 'sent', 'ok', 'results', 'subs', 'errors']) {
        if (r[k] != null) bits.add('$k=${r[k]}');
      }
    }
    final tail = bits.isEmpty ? '' : ' (${bits.join(' · ')})';
    return 'السيرفر بعت تنبيه تجريبي$tail — الإشعار هيظهر حتى لو التطبيق مفتوح. لو ماوصلش يبقى المشكلة في الجهاز مش في الحساب';
  } catch (e) {
    return 'تعذر إرسال التنبيه التجريبي: $e';
  }
}

/// إشعار محلي فوري من غير سيرفر — بيقلب إن الإشعارات بتظهر والتطبيق مفتوح.
Future<bool> showLocalTestNotification() async {
  try {
    final plugin = await _plugin();
    if (plugin == null) return false;
    await plugin.show(
      id: 777001,
      title: 'تنبيه تجريبي (محلي)',
      body: 'لو شفت التنبيه ده والتطبيق مفتوح قدامك يبقى الإشعارات شغالة على النظام',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          androidMessagesChannelV2.id,
          androidMessagesChannelV2.name,
          channelDescription: androidMessagesChannelV2.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: 'ic_stat_ghazl',
          color: const Color(0xFF1976D2),
        ),
      ),
    );
    return true;
  } catch (e) {
    debugPrint('local test notif failed: $e');
    return false;
  }
}

/// إلغاء التسجيل وقت الخروج عشان الجهاز ما يفضلش يستقبل إشعارات حساب خرج.
Future<void> unregisterPush(ApiClient api) async {
  try {
    final t = await FirebaseMessaging.instance.getToken();
    if (t != null && t.isNotEmpty) {
      await api.post('/push/fcm/delete', body: {'token': t});
    }
  } catch (_) {}
  _lastToken = null;
}


FlutterLocalNotificationsPlugin? _localPlugin;

/// بيتظبط من app.dart: بيوصّل ضغطات أزرار إشعار المكالمة (رد/رفض) للمتحكم.
void Function(String action, String payload)? onCallNotificationAction;

void _onNotifResponse(NotificationResponse r) {
  final h = onCallNotificationAction;
  if (h == null) return;
  h(r.actionId ?? '', r.payload ?? '');
}

Future<FlutterLocalNotificationsPlugin?> _plugin() async {
  try {
    _localPlugin ??= FlutterLocalNotificationsPlugin();
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _localPlugin!.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: _onNotifResponse,
      onDidReceiveBackgroundNotificationResponse: notifBackgroundResponse,
    );
    final a = _localPlugin!.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    // قنوات الإصدار الحالي بس — القديمة مبنعملهاش ومبنستخدمهاش.
    await a?.createNotificationChannel(androidMessagesChannelV2);
    await a?.createNotificationChannel(androidCallsChannelV3);
    return _localPlugin;
  } catch (e) {
    debugPrint('local notif init failed: $e');
    return null;
  }
}

/// إشعار رسالة جديدة + بادج بالعدد على أيقونة التطبيق (عداد الرسايل برة).
Future<int> _bumpUnread() async {
  try {
    final sp = await SharedPreferences.getInstance();
    final n = (sp.getInt('unread_count') ?? 0) + 1;
    await sp.setInt('unread_count', n);
    return n;
  } catch (_) {
    return 1;
  }
}

/// آخر إشعارات اتعرضت (مفتاح → وقت) — عشان نفس الرسالة ما تتكررش مرتين.
final Map<String, DateTime> _recentNotifs = {};

/// النص كان بيظهر مرتين: السيرفر بيحط العنوان جوه الجسم، أو بيبعت نفس
/// الجملة مرتين. بننضّفه قبل العرض.
String _dedupeBody(String title, String body) {
  var b = body.trim();
  final t = title.trim();
  if (t.isNotEmpty) {
    if (b == t) return '';
    while (b.startsWith(t)) {
      b = b.substring(t.length).trim();
    }
  }
  final half = b.length ~/ 2;
  if (b.length > 24 && half > 0) {
    final a = b.substring(0, half).trim();
    final z = b.substring(b.length - half).trim();
    if (a == z) b = a;
  }
  return b;
}

Future<void> showMessageNotification(Map<String, dynamic> data) async {
  try {
    final plugin = await _plugin();
    if (plugin == null) return;
    final title = (data['title'] ?? 'رسالة جديدة').toString();
    // الرسايل اللي مش نص: نقول نوعها بدل ما تطلع فاضية.
    final kind = (data['kind'] ?? data['msg_kind'] ?? data['media'] ?? '').toString().toLowerCase();
    var raw = (data['body'] ?? '').toString();
    if (raw.trim().isEmpty) {
      if (kind.contains('image') || kind.contains('photo')) {
        raw = '📷 صورة';
      } else if (kind.contains('audio') || kind.contains('voice')) {
        raw = '🎤 رسالة صوتية';
      } else if (kind.contains('video')) {
        raw = '🎬 فيديو';
      } else if (kind.contains('file') || kind.contains('doc')) {
        raw = '📎 ملف';
      }
    }
    if (raw.length > 140) raw = '${raw.substring(0, 140)}…';
    final body = _dedupeBody(title, raw);
    // مفتاح التكرار: السيرفر بيبعت tag، ولو مفيش بنستخدم المحادثة + النص.
    final key = (data['tag'] ?? '').toString().isNotEmpty
        ? (data['tag'] ?? '').toString()
        : '${data['conv'] ?? data['conversation_id'] ?? ''}|$title|$body';
    final now = DateTime.now();
    final last = _recentNotifs[key];
    if (last != null && now.difference(last) < const Duration(seconds: 45)) return;
    if (_recentNotifs.length > 60) _recentNotifs.clear();
    _recentNotifs[key] = now;
    // نفس الـid لنفس المفتاح: التكرار بيستبدل الإشعار بدل ما يكرره.
    final notifId = key.hashCode & 0x7fffffff;
    // العدد اللي على الأيقونة: من السيرفر لو بعته، وإلا عدّاد محلي.
    final fromServer = int.tryParse('${data['unread'] ?? data['badge'] ?? ''}');
    final unread = fromServer ?? await _bumpUnread();
    await plugin.show(
      id: notifId,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          androidMessagesChannelV2.id,
          androidMessagesChannelV2.name,
          channelDescription: androidMessagesChannelV2.description,
          importance: Importance.high,
          priority: Priority.high,
          number: unread,
          icon: 'ic_stat_ghazl',
          color: const Color(0xFF1976D2),
        ),
      ),
    );
  } catch (e) {
    debugPrint('message notif skipped: $e');
  }
}

/// مسح البادج والرسايل من شريط الإشعارات (لما المستخدم يفتح المحادثة).
Future<void> clearMessageNotifications() async {
  try {
    await _localPlugin?.cancelAll();
    final sp = await SharedPreferences.getInstance();
    await sp.setInt('unread_count', 0);
  } catch (_) {}
}

/// إشعار مكالمة واردة كشاشة مكالمة نظام (بتظهر حتى لو التطبيق مقفول).
/// بتتنادى من معالج الإشعارات في الخلفية أو من التطبيق وهو شغال.
/// معرّف ثابت لإشعار المكالمة — نفس المكالمة ما تتعرضش مرتين، ونقدر نمسحها.
int _callNotifId(String callId, String conv) => ('ghazl-call-${callId.isEmpty ? conv : callId}').hashCode & 0x7fffffff;

/// مسح إشعار/شاشة المكالمة لما تخلص (رد/رفض/انتهاء).
Future<void> endCallNotification(String callId, String conv) async {
  try {
    await FlutterCallkitIncoming.endCall('ghazl-call-${callId.isEmpty ? conv : callId}');
  } catch (_) {}
  try {
    await _localPlugin?.cancel(id: _callNotifId(callId, conv));
  } catch (_) {}
}

Future<void> showIncomingCallScreen(Map<String, dynamic> data) async {
  final conv = (data['conv'] ?? '').toString();
  // جوجل بترفض مفتاح from في data payload، فالسيرفر بيبعت caller.
  final from = (data['caller'] ?? data['from'] ?? 'مكالمة واردة').toString();
  final callId = (data['call_id'] ?? '').toString();
  if (conv.isEmpty) return;
  try {
    await FlutterCallkitIncoming.showCallkitIncoming(CallKitParams(
      id: 'ghazl-call-${callId.isEmpty ? conv : callId}',
      nameCaller: from,
      appName: 'إدارة شركات الغزل',
      type: 0,
      duration: 60000,
      textAccept: 'رد',
      textDecline: 'رفض',
      extra: <String, dynamic>{'conv': conv},
    ));
  } catch (e) {
    debugPrint('callkit skipped: $e');
    // احتياطي: لو CallKit فشل، إشعار عالي الأهمية بنغمة رنين النظام.
    try {
      final plugin = await _plugin();
      await plugin?.show(
        id: _callNotifId(callId, conv),
        title: 'مكالمة صوتية واردة من $from',
        body: 'اضغط للرد',
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            androidCallsChannelV3.id,
            androidCallsChannelV3.name,
            channelDescription: androidCallsChannelV3.description,
            importance: Importance.max,
            priority: Priority.max,
            icon: 'ic_stat_ghazl',
            color: const Color(0xFF1976D2),
            fullScreenIntent: true,
            category: AndroidNotificationCategory.call,
            ongoing: true,
            autoCancel: false,
            sound: const UriAndroidNotificationSound('content://settings/system/ringtone'),
            // أزرار الرد والرفض من برّه من غير ما يفتح التطبيق.
            actions: const <AndroidNotificationAction>[
              AndroidNotificationAction(
                'call_accept',
                'رد',
                showsUserInterface: true,
                cancelNotification: true,
              ),
              AndroidNotificationAction(
                'call_decline',
                'رفض',
                showsUserInterface: false,
                cancelNotification: true,
              ),
            ],
          ),
        ),
        payload: 'call:$callId:$conv',
      );
    } catch (_) {}
  }
}

/// هل قناة الإشعارات دي مقفولة أو أهميتها واطية على الجهاز؟
/// (أندرويد مابيسمحش نرفع أهمية قناة موجودة، فبنستخدم قناة v2 بدلها.)
Future<bool> isChannelWeak(String channelId) async {
  try {
    final plugin = await _plugin();
    final a = plugin?.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (a == null) return false;
    final enabled = await a.areNotificationsEnabled();
    if (enabled == false) return true;
    final list = await a.getNotificationChannels() ?? const <AndroidNotificationChannel>[];
    for (final c in list) {
      if (c.id == channelId) {
        final imp = c.importance;
        return imp == null || imp.index < Importance.high.index;
      }
    }
    return true;
  } catch (_) {
    return false;
  }
}

/// تقرير القنوات لعرضه في شاشة الحالة: id → «مهمة/واطية، مقفولة/مفتوحة».
Future<String> channelsReport() async {
  try {
    final plugin = await _plugin();
    final a = plugin?.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (a == null) return 'مش مدعوم على النظام ده';
    final enabled = await a.areNotificationsEnabled();
    final list = await a.getNotificationChannels() ?? const <AndroidNotificationChannel>[];
    final appParts = <String>[];
    for (final c in list) {
      final imp = c.importance?.name ?? '?';
      if (c.id == 'ghazl_messages_v2' || c.id == 'ghazl_calls_v3') {
        appParts.add('${c.id}: $imp');
      }
    }
    final appTxt = appParts.isEmpty ? 'مفيش' : appParts.join(' · ');
    return 'مفعّلة=${enabled == true ? 'نعم' : 'لأ'} · القنوات: $appTxt';
  } catch (e) {
    return 'تعذر قراءة القنوات: $e';
  }
}

/// ضغط «رفض» على إشعار المكالمة والتطبيق مقفول: بنرفض على السيرفر من غير
/// ما نفتح التطبيق (مفيش WebRTC في isolate الخلفية، والرفض مش محتاج صوت).
@pragma('vm:entry-point')
Future<void> notifBackgroundResponse(NotificationResponse r) async {
  final payload = r.payload ?? '';
  if (!payload.startsWith('call:')) return;
  final id = payload.split(':')[1];
  if (id.isEmpty) return;
  try {
    DartPluginRegistrant.ensureInitialized();
  } catch (_) {}
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  try {
    final api = await ApiClient.create();
    await api.post('/call/end', body: {'id': id, 'state': 'declined'});
  } catch (e) {
    debugPrint('bg decline failed: $e');
  }
  try {
    await FlutterCallkitIncoming.endCall('ghazl-call-$id');
  } catch (_) {}
}

/// معالج الإشعارات والتطبيق مقفول — لازم يكون top-level وبيتنادى من main.
@pragma('vm:entry-point')
Future<void> pushBackgroundHandler(RemoteMessage message) async {
  // لازم قبل أي بلجن في isolate الخلفية، وإلا النداءات بتفشل بصمت.
  try {
    DartPluginRegistrant.ensureInitialized();
  } catch (_) {}
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  final data = message.data;
  final type = (data['type'] ?? '').toString();
  if (type == 'call') {
    await showIncomingCallScreen(data);
    return;
  }
  // لو الرسالة فيها notification، النظام بيعرضها — بس لو قناته على الجهاز
  // واطية/مقفولة مفيش حاجة هتظهر، فبنعرضها إحنا على قناة v2.
  if (message.notification != null) {
    final weak = await isChannelWeak((message.notification?.android?.channelId ?? 'ghazl_messages_v2'));
    if (!weak) return;
  }
  await showMessageNotification(data);
}
