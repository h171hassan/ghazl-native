import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/prefs.dart';
import '../core/app_reset.dart';
import '../core/crash_log.dart';
import '../core/app_update.dart';
import '../core/push_service.dart';
import '../core/session.dart';
import '../features/common/update_screen.dart';
import '../features/messages/call_controller.dart';
import 'router.dart';
import 'theme.dart';

class GhazlApp extends ConsumerStatefulWidget {
  const GhazlApp({super.key});

  @override
  ConsumerState<GhazlApp> createState() => _GhazlAppState();
}

class _GhazlAppState extends ConsumerState<GhazlApp> with WidgetsBindingObserver {
  StreamSubscription<RemoteMessage>? _fgPush;
  bool _callOpen = false;
  Timer? _incomingPoll;
  Timer? _presenceTimer;
  bool _inForeground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _listenCalls();
    // شبكة أمان: لو الـpush اتأخر أو ما وصلش، بنسأل السيرفر كل 15 ثانية
    // والتطبيق في المقدمة — الرنة بتيجي في 15 ثانية بالكتير.
    _incomingPoll = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_inForeground) return;
      _maybeShowCall();
    });
    // نبضة الحضور: السيرفر بيعتبر العضو أونلاين لو شافه خلال 65 ثانية.
    _presenceTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (!_inForeground) return;
      ref.read(apiClientProvider).post('/presence/ping').catchError((_) => <String, dynamic>{});
    });
    // فرض آخر وضع: مسح أي حالة قديمة من نسخة سابقة (بادج/قنوات/توكن).
    Future.microtask(() async {
      await syncAppStateVersion();
      // تجهيز ICE/TURN قبل أي مكالمة، وشاشة المكالمة تفتح فورًا لو فيه رنة.
      unawaited(ref.read(callControllerProvider.notifier).warmIce());
      _maybeShowCall();
      await ref.read(sessionProvider.notifier).restore();
      // إعادة تسجيل توكن الإشعارات عند كل فتح — مش عند الدخول بس، عشان لو
      // التسجيل فشل مرة (شبكة/إذن) يتصلح لوحده بدل ما يفضل ميت.
      unawaited(registerPush(ref.read(apiClientProvider)));
    });
  }

  /// مكالمة جاية: إشعار النظام + فتح شاشة المكالمة. بيتنادى عند الرجوع للتطبيق
  /// أو عند وصول إشعار مكالمة وهو شغال — مش polling دوري.
  /// بيفتح شاشة المكالمة على طول — من غير أي انتظار شبكة.
  void _pushCallScreen() {
    if (_callOpen) return;
    _callOpen = true;
    try {
      ref.read(routerProvider).push('/call');
    } catch (_) {}
    // بعد شوية بنسمح بفتحها تاني لو المكالمة اتقفلت.
    Future<void>.delayed(const Duration(seconds: 4), () {
      if (ref.read(callControllerProvider).phase == CallPhase.idle) _callOpen = false;
    });
  }

  Future<void> _maybeShowCall() async {
    if (_callOpen) return;
    final ctrl = ref.read(callControllerProvider.notifier);
    if (ref.read(callControllerProvider).busy) return;
    final ok = await ctrl.checkIncoming();
    if (!ok || !mounted) return;
    _pushCallScreen();
  }

  void _listenCalls() {
    // التطبيق مفتوح: أندرويد مش بيعرض إشعار تلقائيًا، فلازم نعرضه إحنا.
    try {
      _fgPush = FirebaseMessaging.onMessage.listen((m) async {
        // أندرويد مش بيعرض إشعار من نفسه والتطبيق في المقدمة، فلازم نعرضه إحنا
        // على مستوى النظام. وبعض الرسايل بتيجي بـ notification جوه الـmessage
        // مش في data — فبندمجهم عشان النص ما يطلعش فاضي.
        final data = <String, dynamic>{};
        m.data.forEach((k, v) => data[k] = v);
        final n = m.notification;
        if (n != null) {
          if ((data['title'] ?? '').toString().trim().isEmpty && (n.title ?? '').isNotEmpty) {
            data['title'] = n.title!;
          }
          if ((data['body'] ?? '').toString().trim().isEmpty && (n.body ?? '').isNotEmpty) {
            data['body'] = n.body!;
          }
        }
        final chan = m.notification?.android?.channelId;
        if ((data['channel'] ?? '').toString().trim().isEmpty && (chan ?? '').isNotEmpty) {
          data['channel'] = chan!;
        }
        final type = (data['type'] ?? '').toString();
        if (type == 'call') {
          // الشاشة تطلع فورًا من بيانات الإشعار، والشبكة تتأكد بعدين.
          ref.read(callControllerProvider.notifier).primeIncoming(data);
          _pushCallScreen();
          unawaited(showIncomingCallScreen(data));
          unawaited(_maybeShowCall());
        } else {
          try {
            await showMessageNotification(data);
          } catch (e, st) {
            CrashLog.record(e, st, where: 'foreground-push');
          }
        }
      });
    } catch (_) {}
    // المستخدم دوس على الإشعار والتطبيق كان في الخلفية.
    try {
      FirebaseMessaging.onMessageOpenedApp.listen(_openFromPush);
    } catch (_) {}
    // أزرار شاشة المكالمة الأصلية (CallKit) وأزرار الإشعار: رد/رفض.
    try {
      FlutterCallkitIncoming.onEvent.listen((event) {
        final name = '${event?.event}'.toLowerCase();
        final ctrl = ref.read(callControllerProvider.notifier);
        if (name.contains('accept')) {
          _pushCallScreen();
          unawaited(ctrl.accept());
        } else if (name.contains('decline')) {
          unawaited(ctrl.hangup(decline: true));
        } else if (name.contains('timeout') || name.contains('ended')) {
          if (ref.read(callControllerProvider).busy) unawaited(ctrl.hangup());
        }
      });
    } catch (_) {}
    // ضغطات أزرار إشعار المكالمة (احتياطي لو CallKit مش متاح).
    onCallNotificationAction = (action, payload) {
      final ctrl = ref.read(callControllerProvider.notifier);
      if (action == 'call_accept' || action == 'accept') {
        _pushCallScreen();
        unawaited(ctrl.accept());
      } else if (action == 'call_decline' || action == 'decline') {
        unawaited(ctrl.hangup(decline: true));
      }
    };
    // التطبيق كان مقفول خالص واتفتح من الإشعار.
    try {
      FirebaseMessaging.instance.getInitialMessage().then((m) {
        if (m == null) return;
        Future<void>.delayed(const Duration(milliseconds: 1200), () => _openFromPush(m));
      });
    } catch (_) {}
  }

  /// فتح الشاشة الصح حسب نوع الإشعار.
  void _openFromPush(RemoteMessage m) {
    final data = m.data;
    final type = (data['type'] ?? '').toString();
    if (type == 'call') {
      // فتح شاشة المكالمة فورًا من بيانات الإشعار، والشبكة تتأكد بعدين.
      ref.read(callControllerProvider.notifier).primeIncoming(data);
      _pushCallScreen();
      unawaited(_maybeShowCall());
      return;
    }
    final conv = (data['conv'] ?? data['conversation_id'] ?? '').toString();
    try {
      final router = ref.read(routerProvider);
      router.push(conv.isEmpty ? '/messages' : '/messages/$conv');
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inForeground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed) {
      _maybeShowCall();
      unawaited(registerPush(ref.read(apiClientProvider)));
      // لو المدير عدّل صلاحياتي وأنا برّه التطبيق، الصفحات تتحدّث عند الرجوع.
      unawaited(ref.read(sessionProvider.notifier).restore());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _incomingPoll?.cancel();
    _presenceTimer?.cancel();
    _fgPush?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // إجبار التحديث: مفيش استخدام قبل ما الجهاز يبقى على آخر إصدار.
    final upd = ref.watch(appUpdateProvider);
    if (upd.required) {
      return const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: UpdateScreen(),
      );
    }
    // الراوتر يتعمل مرة واحدة، وبيقرأ حالة الدخول من غير ما يعيد البناء.
    final router = ref.watch(routerProvider);
    final prefs = ref.watch(prefsProvider);
    return MaterialApp.router(
      title: 'إدارة شركات الغزل',
      debugShowCheckedModeBanner: false,
      theme: GhazlTheme.light(accent: GhazlTheme.accents[prefs.accent] ?? GhazlTheme.navy),
      darkTheme: GhazlTheme.dark(accent: GhazlTheme.accents[prefs.accent] ?? GhazlTheme.navy),
      themeMode: themeModeOf(prefs),
      // الواجهة عربي فقط حاليًا: أي قيمة قديمة 'en' في الإعدادات متأثرش على اللغة.
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox(),
      ),
      routerConfig: router,
    );
  }
}
