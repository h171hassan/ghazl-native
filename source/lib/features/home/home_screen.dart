import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/api_cache.dart';
import '../../core/api_client.dart';
import '../../core/access.dart';
import '../../core/session.dart';
import '../../core/unread.dart';
import '../../data/models/maintenance.dart';
import '../common/company_logo.dart';
import '../ops/review_screen.dart';
import '../common/user_avatar.dart';

/// لوحة القيادة: تحية، كارت الشركة، ٤ مؤشرات، اعتمادات مستنية، اختصارات، وآخر النشاط.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

/// تحويل آمن لأي رقم جاي من السيرفر (int أو double أو نص) — بدل cast ممكن يوقع.
double _num(dynamic v) {
  if (v is num) return v.toDouble();
  if (v == null) return 0;
  return double.tryParse(v.toString()) ?? 0;
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  /// الرئيسية: الأربع قراءات بتتم **بالتوازي** (مش واحدة ورا التانية) عشان
  /// وقت الفتح يبقى زمن أبطأ طلب مش مجموع الأربعة.
  bool _refreshing = false;

  Future<Map<String, dynamic>> _load() async {
    final api = ref.read(apiClientProvider);
    // كاش الأول: الرئيسية تظهر فورًا، وبعدين تحديث في الخلفية.
    final cached = await ApiCache.read('home');
    if (cached is Map<String, dynamic>) {
      if (!_refreshing) {
        _refreshing = true;
        Future<void>(() async {
          try {
            final fresh = await _fetch(api);
            await ApiCache.write('home', _serializable(fresh));
            if (mounted) setState(() => _future = Future.value(fresh));
          } catch (_) {} finally {
            _refreshing = false;
          }
        });
      }
      return cached;
    }
    final fresh = await _fetch(api);
    await ApiCache.write('home', _serializable(fresh));
    return fresh;
  }

  /// بنخزّن الأرقام بس (النشاط بيتحمّل من الشبكة).
  Map<String, dynamic> _serializable(Map<String, dynamic> d) => {
        for (final e in d.entries)
          if (e.key != 'activity') e.key: e.value,
      };

  /// الأرقام المعروضة على كروت الاستحقاق لازم تطابق الصفحات اللي بتفتح منها،
  /// فبنحسبها من نفس قائمة الخطط بدل أرقام السيرفر المجملة.
  Future<Map<String, dynamic>> _fetch(ApiClient api) async {
    final base = await _fetchBase(api);
    final out = Map<String, dynamic>.from(base);
    try {
      final raw = await api.get('/pm/schedules');
      final plans = ((raw is Map ? (raw['schedules'] ?? raw['items']) : raw) as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PmSchedule.fromJson)
          .toList();
      if (plans.isNotEmpty) {
        out['dueToday'] = plans.where((p) => !p.overdue && (p.daysLeft == 0 || p.daysLeft == 1)).length;
        out['dueTotal'] = plans.where((p) => p.overdue || p.daysLeft == 0 || p.daysLeft == 1).length;
        out['overdue'] = plans.where((p) => p.overdue).length;
      }
    } catch (_) {}
    return out;
  }

  Future<Map<String, dynamic>> _fetchBase(ApiClient api) async {
    // طلب واحد مجمّع بدل 5 طلبات — لو المسار لسه مش منشور بنرجع للطريقة القديمة.
    try {
      final home = await api.get('/home');
      if (home is Map<String, dynamic>) {
        final parsed = _fromHome(home);
        if (parsed != null) return parsed;
      }
    } catch (_) {}
    final results = await Future.wait<dynamic>([
      _safe(() => api.get('/work-orders/kpi')),
      _safe(() => api.get('/items')),
      _safe(() => api.get('/machines')),
      _safe(() => api.get('/records')),
      _safe(() => api.get('/maintenance/kpi')),
    ]);
    var openOrders = 0, overdue = 0, lowItems = 0, downMachines = 0, pendingNotes = 0;
    var dueToday = 0, dueTotal = 0;
    List<Map<String, dynamic>> activity = const [];
    final w = results[0];
    if (w is Map) {
      openOrders = int.tryParse('${w['open'] ?? 0}') ?? 0;
      overdue = int.tryParse('${w['overdue'] ?? 0}') ?? 0;
    }
    // الصيانات المتأخرة والمستحقة بتيجي من /maintenance/kpi (مصدر السيرفر الرسمي).
    final mk = results[4];
    if (mk is Map) {
      final kOverdue = int.tryParse('${mk['overdue'] ?? ''}') ?? -1;
      if (kOverdue >= 0) overdue = kOverdue;
      dueToday = int.tryParse('${mk['due_today'] ?? 0}') ?? 0;
      dueTotal = int.tryParse('${mk['due_total'] ?? 0}') ?? 0;
    }
    final items = (results[1] as List? ?? const []).whereType<Map<String, dynamic>>();
    lowItems = items.where((i) {
      final rp = i['reorder_point'];
      final bal = i['balance'];
      if (rp == null || bal == null) return false;
      return _num(bal) <= _num(rp);
    }).length;
    final ms = (results[2] as List? ?? const []).whereType<Map<String, dynamic>>();
    downMachines = ms.where((m) => (m['status'] ?? '') == 'down').length;
    final recs = (results[3] as List? ?? const []).whereType<Map<String, dynamic>>().toList();
    pendingNotes = recs.where((r) => (r['status'] ?? 'open') != 'closed').length;
    activity = recs.take(4).toList();
    return {
      'openOrders': openOrders,
      'overdue': overdue,
      'dueToday': dueToday,
      'dueTotal': dueTotal,
      'lowItems': lowItems,
      'downMachines': downMachines,
      'pendingNotes': pendingNotes,
      'activity': activity,
    };
  }

  /// قراءة الرد المجمّع `/home` وتحويله لأرقام الكروت.
  Map<String, dynamic>? _fromHome(Map<String, dynamic> h) {
    final m = h['maintenance'];
    final wo = h['work_orders'];
    final counts = h['counts'];
    if (m is! Map && wo is! Map && counts is! Map) return null;
    int n(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? 0}') ?? 0;
    return {
      'openOrders': wo is Map ? n(wo['open']) : 0,
      'overdue': m is Map ? n(m['overdue']) : 0,
      'dueToday': m is Map ? n(m['due_today']) : 0,
      'dueTotal': m is Map ? n(m['due_total']) : 0,
      'lowItems': counts is Map ? n(counts['low_stock']) : 0,
      'downMachines': counts is Map ? n(counts['stopped_machines']) : 0,
      'pendingNotes': 0,
      'activity': const <Map<String, dynamic>>[],
    };
  }

  Future<dynamic> _safe(Future<dynamic> Function() call) async {
    try {
      return await call();
    } catch (_) {
      return null;
    }
  }


  void _reload() {
    ref.invalidate(pendingReviewsProvider);
    setState(() => _future = _load());
  }

  static const _shortcuts = <(String, IconData, String)>[
    ('/maintenance/today', Icons.build_outlined, 'تسجيل صيانة'),
    ('/quality/check', Icons.science_outlined, 'فحص عيب'),
    ('/stock/move', Icons.shopping_cart_outlined, 'حركة مخزون'),
    ('/ops/reports', Icons.edit_outlined, 'تقرير وردية'),
    ('/maintenance/qr', Icons.qr_code_scanner, 'QR ماكينة'),
  ];

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    final access = ref.watch(accessProvider);
    // عدد اللي مستني اعتماد المدير — من نفس مصدر صفحة المراجعة.
    final _pending = ref.watch(pendingReviewsProvider);
    const days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
    const months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
    final now = DateTime.now();
    final dateStr = '${days[now.weekday - 1]} ${now.day} ${months[now.month - 1]}';
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async => _reload(),
          child: FutureBuilder<Map<String, dynamic>>(
            future: _future,
            builder: (context, snap) {
              final d = snap.data ?? const <String, dynamic>{};
              final loading = snap.connectionState == ConnectionState.waiting;
              return ListView(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                children: [
                  Row(
                    children: [
                      const CompanyLogo(size: 40),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('أهلاً ${me?.name ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            Text(
                              '${(me?.companyName ?? '').isEmpty ? 'شركتك' : me!.companyName} · $dateStr',
                              style: TextStyle(fontSize: 11.5, color: Theme.of(context).textTheme.bodySmall?.color),
                            ),
                          ],
                        ),
                      ),
                      // شارة عدد الرسايل غير المقروءة على زرار الرسايل نفسه.
                      Consumer(builder: (context, ref, _) {
                        final unread = ref.watch(unreadProvider);
                        final icon = const Icon(Icons.mail_outline);
                        return IconButton(
                          tooltip: 'الرسايل',
                          onPressed: () => context.push('/messages'),
                          icon: unread <= 0
                              ? icon
                              : Badge(
                                  label: Text(unread > 99 ? '99+' : '$unread'),
                                  child: icon,
                                ),
                        );
                      }),
                      GestureDetector(
                        onTap: () => context.push('/settings/account'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: UserAvatar(
                            username: me?.username ?? '',
                            name: me?.name ?? '',
                            radius: 17,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  GhazlCard(
                    child: Row(
                      children: [
                        const CompanyLogo(size: 44, radius: 12),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text((me?.companyName ?? 'شركتك'),
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 2),
                              Text('${me?.name ?? ''} · ${me?.role == 'manager' ? 'مدير' : 'موظف'}',
                                  style: TextStyle(fontSize: 11, color: Theme.of(context).textTheme.bodySmall?.color)),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_left, size: 20),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (loading)
                    const Padding(padding: EdgeInsets.symmetric(vertical: 30), child: Center(child: CircularProgressIndicator()))
                  else ...[
                    Row(
                      children: [
                        if (access.can('maint_orders'))
                        Expanded(
                          child: KpiCard(
                            value: '${d['openOrders'] ?? 0}',
                            label: 'أوامر شغل مفتوحة',
                            icon: Icons.list_alt,
                            color: const Color(0xFF2B6CB0),
                            onTap: () => context.push('/maintenance/orders'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (access.can('maint_plans'))
                        Expanded(
                          child: KpiCard(
                            value: '${d['overdue'] ?? 0}',
                            label: 'صيانة متأخرة',
                            icon: Icons.warning_amber_rounded,
                            color: GhazlTheme.danger,
                            onTap: () => context.push('/maintenance/plans?filter=overdue'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (access.can('maint_today'))
                        Expanded(
                          child: KpiCard(
                            value: '${d['dueToday'] ?? 0}',
                            label: 'صيانات مستحقة النهاردة',
                            icon: Icons.event_available_outlined,
                            color: const Color(0xFFB45309),
                            onTap: () => context.push('/maintenance/plans?filter=today'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (access.can('maint_plans'))
                        Expanded(
                          child: KpiCard(
                            value: '${_num(d['overdue']).toInt() + _num(d['dueToday']).toInt()}',
                            label: 'المستحق (متأخر + النهاردة)',
                            icon: Icons.event_note_outlined,
                            color: const Color(0xFF2B6CB0),
                            onTap: () => context.push('/maintenance/plans?filter=due'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (access.can('stock'))
                        Expanded(
                          child: KpiCard(
                            value: '${d['lowItems'] ?? 0}',
                            label: 'أصناف تحت حد الطلب',
                            icon: Icons.shopping_cart_outlined,
                            color: const Color(0xFFB45309),
                            onTap: () => context.push('/stock?filter=low'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (access.can('machines'))
                        Expanded(
                          child: KpiCard(
                            value: '${d['downMachines'] ?? 0}',
                            label: 'ماكينات متوقفة',
                            icon: Icons.build_circle_outlined,
                            color: const Color(0xFF9A3412),
                            onTap: () => context.push('/machines?status=down'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // كارت «مستني اعتمادك»: بيجمع كل حاجة محتاجة اعتماد المدير
                    // من كل الأقسام (تقارير/ملاحظات/حالات/لوتات) من نفس المصدر
                    // اللي صفحة المراجعة بتقرا منه — فالرقم ما يختلفش عن الواقع.
                    if (access.can('review') && (_pending.value?.length ?? 0) > 0)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F1E33),
                        borderRadius: BorderRadius.circular(GhazlTheme.radius),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${_pending.value?.length ?? 0} عناصر مستنية اعتمادك',
                                  style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 4),
                                const Text('تقارير · ملاحظات تشغيل · حالات · مخزون محجور',
                                    style: TextStyle(color: Colors.white70, fontSize: 11)),
                              ],
                            ),
                          ),
                          FilledButton(
                            onPressed: () => context.push('/review'),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: const Color(0xFF0F1E33),
                              minimumSize: const Size(78, 40),
                            ),
                            child: const Text('اعتماد'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    const SectionTitle('اختصارات سريعة'),
                    Row(
                      children: [
                        for (final s in _shortcuts.where((x) => access.canPath(x.$1)))
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 3),
                              child: GhazlCard(
                                onTap: () => context.push(s.$1),
                                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                                child: Column(
                                  children: [
                                    IconTile(icon: s.$2, size: 38),
                                    const SizedBox(height: 8),
                                    Text(
                                      s.$3,
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, height: 1.2),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (access.can('quality_cases') || access.can('ops_notes'))
                    SectionTitle(
                      'آخر النشاط',
                      action: access.can('ops_notes')
                          ? TextButton(onPressed: () => context.push('/ops/notes'), child: const Text('عرض الكل'))
                          : null,
                    ),
                    if ((d['activity'] as List? ?? const []).isEmpty)
                      GhazlCard(
                        child: Text('مفيش نشاط مسجل',
                            style: TextStyle(fontSize: 12, color: Theme.of(context).textTheme.bodySmall?.color)),
                      )
                    else
                      for (final a in (d['activity'] as List).cast<Map<String, dynamic>>())
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: GhazlCard(
                            onTap: () => context.push('/quality/cases/${a['id']}'),
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                IconTile(
                                  icon: (a['status'] ?? '') == 'closed' ? Icons.check_circle_outline : Icons.error_outline,
                                  color: (a['status'] ?? '') == 'closed' ? Colors.green.shade700 : GhazlTheme.danger,
                                  size: 38,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        (a['summary'] ?? '').toString(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${a['machine'] ?? a['stage'] ?? ''} · ${(a['created_at'] ?? '').toString().replaceAll('T', ' ').split(' ').first}',
                                        style: TextStyle(fontSize: 10.5, color: Theme.of(context).textTheme.bodySmall?.color),
                                      ),
                                    ],
                                  ),
                                ),
                                StatusPill(
                                  (a['status'] ?? '') == 'closed' ? 'مغلق' : 'مفتوح',
                                  color: (a['status'] ?? '') == 'closed' ? Colors.green.shade700 : GhazlTheme.danger,
                                ),
                              ],
                            ),
                          ),
                        ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
