import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/api_client.dart';
import 'core/auth_state.dart';
import 'core/crash_log.dart';
import 'core/notif_channel.dart';
import 'core/push_service.dart';
import 'core/session.dart';

/// نقطة التشغيل. فايربيز بتتظبط لو ملف الإعداد موجود، ولو فشلت التطبيق بيفضل شغال.
Future<void> main() async {
  // حماية عامة: أي خطأ غير متوقع بيتسجل ويعرض رسالة عربية بدل شاشة سوداء.
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    CrashLog.record(details.exception, details.stack, where: 'flutter');
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    CrashLog.record(error, stack, where: 'platform');
    return true;
  };
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return _ErrorCard(details: details);
  };
  runZonedGuarded(() async {
    await _boot();
  }, (Object error, StackTrace stack) {
    CrashLog.record(error, stack, where: 'zone');
  });
}

/// كل التهيئة والتشغيل — متلفوفة في zone بيحميها من أي خطأ غير متوقع.
Future<void> _boot() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    FirebaseMessaging.onBackgroundMessage(pushBackgroundHandler);
  } catch (_) {}
  await _initFirebase();
  await ensureAllChannels();
  final api = await ApiClient.create();
  // آخر جلسة محفوظة: التطبيق يفتح على الرئيسية على طول، وشاشة الدخول مش بتظهر.
  Me? cachedMe;
  try {
    final sp = await SharedPreferences.getInstance();
    // بعد خروج صريح مفيش استرجاع حساب محفوظ — التطبيق يفتح على شاشة الدخول.
    final signedOut = await AuthState.isSignedOut();
    final raw = signedOut ? null : sp.getString('me_cache');
    if (raw != null && raw.isNotEmpty) {
      final j = jsonDecode(raw);
      if (j is Map<String, dynamic>) cachedMe = Me.fromJson(j);
    }
  } catch (_) {}
  // تسخين الاتصال بالتوازي مع تشغيل الواجهة (مش بنستناه).
  unawaited(api.warmup());
  runApp(ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(api),
      initialMeProvider.overrideWithValue(cachedMe),
    ],
    child: const GhazlApp(),
  ));
}

Future<void> _initFirebase() async {
  try {
    await Firebase.initializeApp();
    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(alert: true, badge: true, sound: true);
    final token = await messaging.getToken();
    debugPrint('FCM token: $token');
  } catch (e) {
    debugPrint('Firebase init skipped: $e');
  }
}


/// الشاشة اللي بتظهر مكان أي widget بيفشل في البناء — بدل الشاشة السوداء.
class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.details});

  final FlutterErrorDetails details;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: const Color(0xFF0F1E33),
        padding: const EdgeInsets.all(18),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Color(0xFFE2B93B), size: 34),
            const SizedBox(height: 10),
            const Text('حصل خطأ في عرض الشاشة',
                style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(
              '${details.exception}'.split('\n').first,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 11.5),
            ),
            const SizedBox(height: 12),
            const Text('الخطأ اتسجل — من «إعدادات البرنامج» ← «سجل الأخطاء» تقدر تبعته',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}
