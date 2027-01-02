import 'dart:convert';

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'api_cache.dart';
import 'auth_state.dart';
import 'secure_store.dart';
import 'push_service.dart';

class Membership {
  Membership({required this.companyId, required this.role, required this.status, this.companyName});
  final String companyId;
  final String role;
  final String status;
  final String? companyName;

  factory Membership.fromJson(Map<String, dynamic> j) => Membership(
        companyId: (j['company_id'] ?? '').toString(),
        role: (j['role'] ?? '').toString(),
        status: (j['status'] ?? '').toString(),
        companyName: j['company_name']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'company_id': companyId,
        'role': role,
        'status': status,
        if (companyName != null) 'company_name': companyName,
      };
}

class Me {
  Me({
    required this.username,
    required this.name,
    required this.email,
    required this.memberships,
    this.permissions,
    this.permissionsVersion = 0,
  });
  final String username;
  final String name;
  final String email;
  final List<Membership> memberships;

  /// الصلاحيات المحلولة من السيرفر (مفتاح الصفحة → مسموح؟). null = السيرفر لسه
  /// مش بيرجّعها، فالتطبيق بيمشي على افتراضي الدور.
  final Map<String, bool>? permissions;
  final int permissionsVersion;

  bool get hasServerPermissions => permissions != null && permissions!.isNotEmpty;

  Membership? get active {
    for (final m in memberships) {
      if (m.status == 'active') return m;
    }
    return memberships.isEmpty ? null : memberships.first;
  }

  String get role => active?.role ?? '';
  String get companyId => active?.companyId ?? '';
  String get companyName => active?.companyName ?? '';
  bool get isManager => role == 'manager';
  bool get canMaintain => role == 'manager' || role == 'maintenance';

  Map<String, dynamic> toJson() => {
        'username': username,
        'name': name,
        'email': email,
        'memberships': memberships.map((m) => m.toJson()).toList(),
        if (permissions != null) 'permissions': permissions,
        if (permissionsVersion > 0) 'permissions_version': permissionsVersion,
      };

  factory Me.fromJson(Map<String, dynamic> j) {
    final list = ((j['memberships'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Membership.fromJson)
        .toList();
    // الخادم بيرجّع role و company_name مباشرة بدون قائمة عضويات.
    if (list.isEmpty && (j['role'] != null || j['company_name'] != null)) {
      list.add(Membership(
        companyId: (j['company_id'] ?? '').toString(),
        role: (j['role'] ?? '').toString(),
        status: 'active',
        companyName: j['company_name']?.toString(),
      ));
    }
    Map<String, bool>? perms;
    final rawPerms = j['permissions'];
    if (rawPerms is Map) {
      perms = {
        for (final e in rawPerms.entries)
          e.key.toString(): e.value == true ||
              e.value == 'true' ||
              e.value == 1 ||
              e.value == 'allow' ||
              e.value == 'allowed',
      };
    } else if (rawPerms is List) {
      perms = {for (final k in rawPerms) k.toString(): true};
    }
    return Me(
      username: (j['username'] ?? '').toString(),
      name: (j['name'] ?? j['username'] ?? '').toString(),
      email: (j['email'] ?? '').toString(),
      memberships: list,
      permissions: perms,
      permissionsVersion: j['permissions_version'] is num ? (j['permissions_version'] as num).toInt() : 0,
    );
  }
}

/// يُمرَّر من main() بعد إنشاء العميل.
final apiClientProvider = Provider<ApiClient>((ref) => throw UnimplementedError());

final sessionProvider = NotifierProvider<SessionNotifier, AsyncValue<Me?>>(SessionNotifier.new);

/// آخر مستخدم محفوظ، بيتقرا قبل تشغيل الواجهة عشان التطبيق يفتح على الرئيسية
/// من غير أي لقطة شاشة دخول.
final initialMeProvider = Provider<Me?>((ref) => null);

class SessionNotifier extends Notifier<AsyncValue<Me?>> {
  @override
  AsyncValue<Me?> build() {
    final cached = ref.read(initialMeProvider);
    if (cached != null) return AsyncValue.data(cached);
    return const AsyncValue.loading();
  }

  ApiClient get _api => ref.read(apiClientProvider);

  /// آخر مستخدم ناجح محفوظ على القرص — عشان الشبكة تقطع ما تعملش خروج.
  Future<void> _saveMe(Me me) async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('me_cache', jsonEncode(me.toJson()));
    } catch (_) {}
  }

  Future<Me?> _loadCachedMe() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString('me_cache');
      if (raw == null || raw.isEmpty) return null;
      final j = jsonDecode(raw);
      if (j is Map<String, dynamic>) return Me.fromJson(j);
    } catch (_) {}
    return null;
  }

  Future<void> restore() async {
    // خرج صريح؟ مفيش استرجاع جلسة ولا دخول تلقائي — الشاشة تفضل على الدخول.
    if (await AuthState.isSignedOut()) {
      state = const AsyncValue.data(null);
      return;
    }
    // مهم: مانعملش loading لو فيه مستخدم محفوظ — الـloading بيخلي .value = null
    // والراوتر بيحوّل لشاشة الدخول، وده اللي كان بيحسّس المستخدم إنه خرج.
    if (!state.hasValue) state = const AsyncValue.loading();
    try {
      final j = await _api.get('/me');
      final me = Me.fromJson(j as Map<String, dynamic>);
      state = AsyncValue.data(me);
      unawaited(_saveMe(me));
      unawaited(registerPush(_api));
    } on ApiException catch (e) {
      if (!e.isUnauthorized) {
        // مشكلة شبكة/سيرفر — مش معناها إن المستخدم خرج.
        final cached = await _loadCachedMe();
        if (cached != null) {
          state = AsyncValue.data(cached);
          return;
        }
        state = AsyncValue.error(e, StackTrace.current);
        return;
      }
      final saved = await SecureStore.load();
      if (saved != null) {
        try {
          await _api.post('/auth/login', body: {'email': saved.email, 'password': saved.password});
          final j = await _api.get('/me');
          final me = Me.fromJson(j as Map<String, dynamic>);
          state = AsyncValue.data(me);
          unawaited(_saveMe(me));
          unawaited(registerPush(_api));
          return;
        } catch (_) {}
      }
      final cached = await _loadCachedMe();
      state = AsyncValue.data(cached);
    }
  }

  Future<void> signIn(String email, String password) async {
    state = const AsyncValue.loading();
    try {
      await _api.post('/auth/login', body: {'email': email, 'password': password});
      // دخول يدوي = نلغي علامة الخروج الصريح.
      await AuthState.clearSignedOut();
      final j = await _api.get('/me');
      final me = Me.fromJson(j as Map<String, dynamic>);
      state = AsyncValue.data(me);
      unawaited(_saveMe(me));
      unawaited(registerPush(_api));
    } on ApiException catch (e) {
      state = AsyncValue.error(e, StackTrace.current);
      rethrow;
    }
  }

  Future<void> signOut() async {
    try {
      await _api.post('/logout');
    } catch (_) {}
    await unregisterPush(_api);
    // علامة الخروج الصريح: بتمنع أي دخول تلقائي بعد كده (سايلنت لوجين أو
    // استرجاع جلسة محفوظة). البيانات المحفوظة بتفضل بس لتعبئة شاشة الدخول.
    await AuthState.markSignedOut();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove('me_cache');
      // كاش الشاشات وعدّاد الرسايل يخصوا الحساب القديم — مايفضلوش للحساب الجديد.
      await sp.remove('unread_count');
    } catch (_) {}
    await ApiCache.clearEverything();
    // بيانات الدخول تفضل في التخزين الآمن (بموافقة المستخدم) عشان تتعبّى
    // في شاشة الدخول الجاي، لكن الجلسة نفسها بتتقفل هنا.
    await _api.clearSession();
    state = const AsyncValue.data(null);
  }
}
