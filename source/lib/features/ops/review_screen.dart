import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/time_fmt.dart';

/// عنصر مستني اعتماد المدير — أي نوع من أي قسم.
class ReviewItem {
  ReviewItem({
    required this.id,
    required this.kind,
    required this.kindLabel,
    required this.title,
    required this.subtitle,
    required this.when,
    required this.source,
  });

  final String id;
  final String kind; // reports / notes / exceptions / lots
  final String kindLabel;
  final String title;
  final String subtitle;
  final String when;
  final Map<String, dynamic> source;
}

String _s(dynamic v) => v == null ? '' : v.toString();

/// كل حاجة مستنية اعتماد المدير من كل الأقسام، في مكان واحد.
/// كل مصدر بيتقرأ لوحده — لو واحد فشل الباقي بيفضل شغال.
Future<List<ReviewItem>> loadPendingReviews(ApiClient api) async {
  final out = <ReviewItem>[];

  // ١) تقارير الورديات/الأقسام
  try {
    final raw = await api.get('/reports');
    final list = ((raw is Map ? raw['reports'] : raw) as List? ?? const []);
    for (final r in list.whereType<Map>()) {
      if (_s(r['status']) != 'submitted') continue;
      out.add(ReviewItem(
        id: _s(r['id']),
        kind: 'reports',
        kindLabel: 'تقرير ${_dept(_s(r['department']))}',
        title: '${_shift(_s(r['shift']))} · ${_s(r['report_date'])}',
        subtitle: _s(r['notes']).isEmpty ? 'بدون تفاصيل' : _s(r['notes']),
        when: _s(r['created_at']),
        source: Map<String, dynamic>.from(r),
      ));
    }
  } catch (_) {}

  // ٢) ملاحظات التشغيل
  try {
    final raw = await api.get('/ops-notes');
    final list = ((raw is Map ? raw['notes'] : raw) as List? ?? const []);
    for (final r in list.whereType<Map>()) {
      if (_s(r['status']) != 'submitted') continue;
      out.add(ReviewItem(
        id: _s(r['id']),
        kind: 'notes',
        kindLabel: 'ملاحظة تشغيل',
        title: _s(r['title']).isEmpty ? 'ملاحظة تشغيل' : _s(r['title']),
        subtitle: _s(r['body']).isEmpty ? _s(r['notes']) : _s(r['body']),
        when: _s(r['created_at']),
        source: Map<String, dynamic>.from(r),
      ));
    }
  } catch (_) {}

  // ٣) الحالات الاستثنائية (بانتظار المراجعة)
  try {
    final raw = await api.get('/exceptions');
    final list = ((raw is Map ? raw['exceptions'] : raw) as List? ?? const []);
    for (final r in list.whereType<Map>()) {
      if (_s(r['status']) != 'submitted') continue;
      out.add(ReviewItem(
        id: _s(r['id']),
        kind: 'exceptions',
        kindLabel: 'حالة استثنائية',
        title: _s(r['problem_type']).isEmpty ? 'حالة' : _s(r['problem_type']),
        subtitle: _s(r['description']).isEmpty ? _s(r['notes']) : _s(r['description']),
        when: _s(r['created_at']),
        source: Map<String, dynamic>.from(r),
      ));
    }
  } catch (_) {}

  // ٤) لوتات المخزون المحجورة
  try {
    final raw = await api.get('/lots');
    final list = (raw is List ? raw : (raw is Map ? raw['lots'] : const [])) as List? ?? const [];
    for (final r in list.whereType<Map>()) {
      final st = _s(r['status']);
      if (st != 'quarantine' && st != 'pending') continue;
      out.add(ReviewItem(
        id: _s(r['id']),
        kind: 'lots',
        kindLabel: 'لوت مخزون محجور',
        title: _s(r['item_name']).isEmpty ? 'لوت' : _s(r['item_name']),
        subtitle: 'كمية ${_s(r['qty'])} · ${_s(r['note'])}',
        when: _s(r['created_at']),
        source: Map<String, dynamic>.from(r),
      ));
    }
  } catch (_) {}

  out.sort((a, b) {
    final ta = parseServerTime(a.when);
    final tb = parseServerTime(b.when);
    if (ta == null || tb == null) return 0;
    return tb.compareTo(ta);
  });
  return out;
}

String _dept(String d) => const {
      'spinning': 'الغزل',
      'maintenance': 'الصيانة',
      'quality': 'الجودة',
      'production': 'الإنتاج',
      'accounts': 'الحسابات',
    }[d] ??
    d;

String _shift(String s) => const {'morning': 'صباحي', 'evening': 'مسائي', 'night': 'ليلي'}[s] ?? s;

/// عدّاد «مستني اعتمادك» في الرئيسية.
final pendingReviewsProvider = FutureProvider.autoDispose<List<ReviewItem>>((ref) async {
  return loadPendingReviews(ref.read(apiClientProvider));
});

/// صفحة المراجعة الواحدة: كل المستنّي، اعتماد أو رفض من نفس المكان،
/// وبنفس نداءات الشاشات الأصلية.
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key});

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  late Future<List<ReviewItem>> _future;
  final Set<String> _busy = {};

  ApiClient get _api => ref.read(apiClientProvider);

  @override
  void initState() {
    super.initState();
    _future = loadPendingReviews(_api);
  }

  void _reload() => setState(() => _future = loadPendingReviews(_api));

  Future<void> _act(ReviewItem it, String decision) async {
    var note = '';
    if (decision == 'reject') {
      final c = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('سبب الرفض'),
          content: TextField(controller: c, maxLines: 2, decoration: const InputDecoration(labelText: 'الملاحظة')),
          actions: [
            TextButton(onPressed: () => closeDialog(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => closeDialog(ctx, true), child: const Text('رفض')),
          ],
        ),
      );
      note = c.text.trim();
      c.dispose();
      if (ok != true || note.isEmpty) return;
    }
    final key = '${it.kind}:${it.id}';
    setState(() => _busy.add(key));
    try {
      switch (it.kind) {
        case 'reports':
          await _api.post('/reports/review', body: {
            'id': it.id,
            'decision': decision == 'reject' ? 'rejected' : 'approved',
            if (note.isNotEmpty) 'note': note,
          });
          break;
        case 'notes':
          await _api.post('/ops-notes/review', body: {
            'id': it.id,
            'decision': decision == 'reject' ? 'rejected' : 'approved',
            if (note.isNotEmpty) 'note': note,
          });
          break;
        case 'exceptions':
          await _api.post('/exceptions/review', body: {
            'id': it.id,
            'decision': decision == 'reject' ? 'rejected' : 'approved',
            if (note.isNotEmpty) 'note': note,
          });
          break;
        case 'lots':
          await _api.post('/lots/review', body: {
            'id': it.id,
            'decision': decision == 'reject' ? 'rejected' : 'accepted',
            if (note.isNotEmpty) 'note': note,
          });
          break;
      }
      if (!mounted) return;
      // العنصر يختفي فورًا من الصفحة، والعدّاد في الرئيسية يتحدّث.
      ref.invalidate(pendingReviewsProvider);
      setState(() {
        _busy.remove(key);
        _future = _future.then((list) => list.where((e) => !(e.kind == it.kind && e.id == it.id)).toList());
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(decision == 'reject' ? 'اترفض ورجع لصاحبه' : 'اتعتمد واتنقل لمكانه'),
        backgroundColor: decision == 'reject' ? GhazlTheme.danger : GhazlTheme.navy,
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy.remove(key));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تنفيذ الطلب: $e'), duration: const Duration(seconds: 6)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    // نفس شرط الاعتماد الموجود في شاشات التقارير والملاحظات.
    final canApprove = me?.isManager ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('مستني اعتمادك')),
      backgroundColor: GhazlTheme.bg,
      body: FutureBuilder<List<ReviewItem>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${snap.error}', textAlign: TextAlign.center, style: const TextStyle(color: GhazlTheme.danger)),
                    const SizedBox(height: 10),
                    OutlinedButton(onPressed: _reload, child: const Text('جرّب تاني')),
                  ],
                ),
              ),
            );
          }
          final items = snap.data ?? const <ReviewItem>[];
          if (items.isEmpty) {
            return RefreshIndicator(
              onRefresh: () async => _reload(),
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: const [
                  SizedBox(height: 80),
                  Icon(Icons.task_alt, size: 48, color: GhazlTheme.navy),
                  SizedBox(height: 12),
                  Text('مفيش حاجة مستنية اعتمادك',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                ],
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                Text('${items.length} عنصر مستني اعتمادك',
                    style: const TextStyle(fontSize: 12.5, color: GhazlTheme.muted)),
                const SizedBox(height: 8),
                for (final it in items) _card(it, canApprove),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _card(ReviewItem it, bool canApprove) {
    final key = '${it.kind}:${it.id}';
    final busy = _busy.contains(key);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: GhazlTheme.navy.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(it.kindLabel,
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: GhazlTheme.navy)),
                ),
                const Spacer(),
                if (it.when.isNotEmpty)
                  Text(fmtDayHM(it.when), style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
              ],
            ),
            const SizedBox(height: 8),
            Text(it.title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
            if (it.subtitle.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(it.subtitle, maxLines: 3, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: GhazlTheme.muted)),
            ],
            if (canApprove) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: GhazlTheme.navy),
                      onPressed: busy ? null : () => _act(it, 'approve'),
                      child: busy
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('اعتماد'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: GhazlTheme.danger),
                      onPressed: busy ? null : () => _act(it, 'reject'),
                      child: const Text('رفض'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
