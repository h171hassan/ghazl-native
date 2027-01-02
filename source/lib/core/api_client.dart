import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:path_provider/path_provider.dart';

import 'perf.dart';
import 'auth_state.dart';
import 'secure_store.dart';

/// عميل الـAPI: نفس سيرفر الموقع الحالي، جلسة كوكي زي الويب.
/// الخادم بيسمح للعملاء غير المتصفحة (مفيش Origin)، فالكوكي لوحدها كفاية.
class ApiClient {
  ApiClient(this._dio, this._cookies);

  static const baseUrl = 'https://textiles-analysis.pages.dev/api/v2';

  final Dio _dio;
  final PersistCookieJar _cookies;

  static Future<ApiClient> create() async {
    final dir = await getApplicationSupportDirectory();
    // persistSession: true = مهم جدًا — الكوكي اللي من غير Max-Age (session
    // cookie) بتتخزن على القرص كمان، وده اللي كان بيخلي التطبيق "يخرج" كل
    // مرة يتقفل. PersistCookieJar بيخزن الكوكيز في مجلد دائم مش في الذاكرة.
    final jar = PersistCookieJar(
      storage: FileStorage('${dir.path}/cookies'),
      persistSession: true,
    );
    final dio = Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 25),
      responseType: ResponseType.plain,
      headers: {'accept': 'application/json', 'accept-encoding': 'gzip'},
    ));
    dio.interceptors.add(CookieManager(jar));
    // إعادة استخدام الاتصال: نفس الـHttpClient لكل الطلبات مع keep-alive أطول،
    // عشان كل طلب ما يدفعش تمن TCP+TLS من الأول (ده اللي كان بيخلي /me 1.4 ثانية).
    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final c = HttpClient();
        c.idleTimeout = const Duration(seconds: 90);
        c.connectionTimeout = const Duration(seconds: 10);
        return c;
      },
    );
    return ApiClient(dio, jar);
  }

  Future<void> clearSession() => _cookies.deleteAll();

  /// تسخين الاتصال في الخلفية: DNS + TCP + TLS مرة واحدة عند فتح التطبيق
  /// عشان أول شاشة ما تدفعش التكلفة دي.
  Future<void> warmup() async {
    try {
      await _dio.get('/me', options: Options(validateStatus: (_) => true));
    } catch (_) {}
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => _dio.get(path, queryParameters: query));

  /// طلب صامت (بولينج): مايحاولش إعادة دخول، عشان مايستهلكش المحاولة الوحيدة.
  Future<dynamic> getQuiet(String path, {Map<String, dynamic>? query}) =>
      _send(() => _dio.get(path, queryParameters: query), allowRelogin: false);

  Future<dynamic> post(String path, {Object? body, Map<String, dynamic>? query}) =>
      _send(() => _dio.post(path, data: body ?? const {}, queryParameters: query));

  /// استبدال كامل (صلاحيات المستخدم مثلاً — السيرفر بيستخدم PUT).
  Future<dynamic> put(String path, {Object? body, Map<String, dynamic>? query}) =>
      _send(() => _dio.put(path, data: body ?? const {}, queryParameters: query));

  /// تعديل جزئي (تعديل ملف عمل مثلاً).
  Future<dynamic> patch(String path, {Object? body, Map<String, dynamic>? query}) =>
      _send(() => _dio.patch(path, data: body ?? const {}, queryParameters: query));

  Future<dynamic> delete(String path, {Object? body}) =>
      _send(() => _dio.delete(path, data: body));

  /// رفع ملف (multipart) — بيرجع رد السيرفر زي باقي الطلبات.
  Future<dynamic> postMultipart(
    String path, {
    required Map<String, String> fields,
    required String filePath,
    String fieldName = 'file',
    Map<String, dynamic>? query,
  }) =>
      _send(() async => _dio.post(
            path,
            queryParameters: query,
            data: FormData.fromMap({
              ...fields,
              fieldName: await MultipartFile.fromFile(filePath),
            }),
          ));

  /// رفع بايتس خام (صور/صوت) بالـcontent-type بتاعها.
  Future<dynamic> postBinary(
    String path, {
    required List<int> bytes,
    String contentType = 'application/octet-stream',
    Map<String, dynamic>? query,
  }) =>
      _send(() async => _dio.post(
            path,
            queryParameters: query,
            data: Stream.fromIterable([bytes]),
            options: Options(
              headers: {'content-type': contentType, 'content-length': bytes.length},
            ),
          ));

  /// تنزيل ملف كبايتس (صور/PDF/مستندات).
  Future<List<int>> getBytes(String path, {Map<String, dynamic>? query}) async {
    try {
      final res = await _dio.get<List<int>>(
        path,
        queryParameters: query,
        options: Options(responseType: ResponseType.bytes),
      );
      return res.data ?? const [];
    } on DioException catch (e) {
      final code = e.response?.statusCode ?? 0;
      // رسالة بتقول السبب الحقيقي — مش «تعذر تنزيل الملف» لكل حاجة.
      final msg = switch (code) {
        401 || 403 => 'مش مسموح لك بالملف ده',
        404 => 'الملف ده مش متاح على السيرفر (404)',
        400 => 'طلب التنزيل غير صالح (400)',
        429 => 'محاولات كتير — استنى شوية وجرّب تاني',
        >= 500 => 'السيرفر رجع خطأ ($code) — جرّب بعد شوية',
        0 => 'مفيش نت أو السيرفر مش بيرد',
        _ => 'تعذر تنزيل الملف (كود $code)',
      };
      throw ApiException(message: msg, status: code);
    }
  }

  /// إعادة دخول صامتة مرة واحدة عند أي 401 (جلسة/كوكي انتهت) قبل ما نفشل الطلب.
  Future<bool> _silentRelogin() async {
    if (_reloginTried) return false;
    _reloginTried = true;
    // خرج بنفسه؟ ممنوع أي دخول صامت بعد كده.
    if (await AuthState.isSignedOut()) return false;
    try {
      final saved = await SecureStore.load();
      if (saved == null) return false;
      await _dio.post('/auth/login', data: {'email': saved.email, 'password': saved.password});
      return true;
    } catch (_) {
      return false;
    }
  }

  bool _reloginTried = false;

  Future<dynamic> _send(Future<Response<String>> Function() run, {bool allowRelogin = true}) async {
    final sw = Stopwatch()..start();
    try {
      final res = await run();
      sw.stop();
      // قياس السرعة: بنسجل المسار والمدة (بدون أي بيانات).
      unawaited(Perf.record(res.requestOptions.path, sw.elapsedMilliseconds));
      // أي طلب ناجح معناها الجلسة سليمة — نسمح بمحاولة إعادة دخول جديدة بعدين.
      _reloginTried = false;
      final text = res.data ?? '';
      if (text.isEmpty) return null;
      return jsonDecode(text);
    } on DioException catch (e) {
      final code = e.response?.statusCode ?? 0;
      final data = e.response?.data;
      String message = 'تعذر الاتصال بالسيرفر';
      if (data is String && data.isNotEmpty) {
        try {
          final j = jsonDecode(data);
          if (j is Map && j['error'] != null) message = _ar(j['error'].toString());
        } catch (_) {
          final t = data.trim();
          message = t.length > 160 ? '${t.substring(0, 160)}…' : t;
        }
      }
      if (code == 401 || code == 403) {
        // جلسة انتهت؟ بنعمل دخول صامت ونعيد الطلب مرة واحدة.
        if (allowRelogin && code == 401 && !_reloginTried && await _silentRelogin()) {
          try {
            final res = await run();
            final text = res.data ?? '';
            if (text.isEmpty) return null;
            return jsonDecode(text);
          } catch (_) {}
        }
        // المسار مع الرسالة — عشان نعرف أي نداء اللي اترفض بالظبط.
        throw ApiException(message: '$message [$code] · ${e.requestOptions.path}', status: code);
      }
      if (code == 0) {
        final type = e.type;
        final offline = type == DioExceptionType.connectionError || e.error is SocketException;
        final timedOut = type == DioExceptionType.connectionTimeout ||
            type == DioExceptionType.receiveTimeout ||
            type == DioExceptionType.sendTimeout;
        throw ApiException(
          message: offline
              ? 'مفيش نت — جرّب تاني لما الاتصال يرجع'
              : timedOut
                  ? 'السيرفر مش بيرد — جرّب تاني'
                  : 'تعذر إكمال الطلب (${type.name})',
        );
      }
      // بنحط كود الحالة مع الرسالة دايمًا — «internal» لوحدها مش بتقول حاجة،
      // «internal [500]» بتقول إنها مشكلة سيرفر مش مشكلة تسجيل.
      throw ApiException(message: '$message [$code] · ${e.requestOptions.path}', status: code);
    }
  }

  static String _ar(String code) => switch (code) {
        'internal' => 'خطأ داخلي في السيرفر',
        'wrong email or password' => 'البريد أو كلمة المرور غلط',
        'locked, try later' => 'الحساب مقفول مؤقتًا، جرّب بعد شوية',
        'pending' => 'العضوية لسه مستنية موافقة المدير',
        'no_access' => 'مفيش شركة فعّالة على الحساب',
        'bad json' => 'الطلب غير صالح',
        'no_message_yet' => 'لسه مفيش رسالة منك للبوت — ابعت /start للبوت الأول وبعدين اضغط «تحققت من الربط»',
        'no telegram token saved yet' => 'بوت الشركة مش متظبط على السيرفر — كلّم المدير',
        'telegram rejected the token' => 'توكن البوت مرفوض على تليجرام — كلّم المدير',
        'managers only' => 'الإجراء ده للمديرين بس',
        'trial_restricted' => 'الميزة دي مش متاحة في نسخة التجربة',
        'subscription_expired' => 'انتهى اشتراك الشركة — تواصل مع إدارة المنصة',
        'company_expired' => 'انتهى اشتراك الشركة — تواصل مع إدارة المنصة',
        'bad origin' => 'الطلب مرفوض من السيرفر — جرّب تاني',
        'telegram unreachable' => 'تليجرام مش بيرد دلوقتي — جرّب بعد شوية',
        'forbidden' => 'مش مسموح لك بالإجراء ده',
        _ => code,
      };
}

class ApiException implements Exception {
  ApiException({required this.message, this.status = 0});
  ApiException.unauthorized(this.message) : status = 401;

  final String message;
  final int status;

  bool get isUnauthorized => status == 401 || status == 403;

  @override
  String toString() => message;
}
