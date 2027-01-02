import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/api_cache.dart';
import '../../core/session.dart';
import '../../data/models/machine.dart';
import '../../data/models/maintenance.dart';
import '../maintenance/log_detail_sheet.dart';
import '../../app/ui.dart';

/// بطاقة الماكينة: حالتها، خطط الصيانة الوقائية، وسجل الأعطال والإصلاحات.
class MachineDetailScreen extends ConsumerStatefulWidget {
  const MachineDetailScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<MachineDetailScreen> createState() => _MachineDetailScreenState();
}

class _MachineDetailScreenState extends ConsumerState<MachineDetailScreen> {
  /// الحالة المعروضة فورًا بعد ضغط تشغيل/إيقاف (قبل تأكيد السيرفر).
  Machine? _optimistic;
  late Future<_MachineBundle> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_MachineBundle> _load() async {
    final api = ref.read(apiClientProvider);
    final machinesRaw = await api.get('/machines');
    final machines = ((machinesRaw is Map ? machinesRaw['machines'] : machinesRaw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Machine.fromJson)
        .toList();
    Machine? machine;
    for (final m in machines) {
      if (m.id == widget.id) {
        machine = m;
        break;
      }
    }
    final plansRaw = await api.get('/pm/schedules');
    final plans = ((plansRaw is Map ? plansRaw['schedules'] : plansRaw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PmSchedule.fromJson)
        .where((p) => p.machineId == widget.id)
        .toList();
    final logsRaw = await api.get('/machines/log');
    final logs = ((logsRaw is Map ? logsRaw['logs'] : logsRaw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(MaintLog.fromJson)
        .where((l) => l.machineId == widget.id)
        .toList();
    // كل تسجيلات الماكينة دي (من التطبيق أو الموقع أو البوت) الأحدث الأول.
    logs.sort((a, b) {
      final da = a.doneDate.isNotEmpty ? a.doneDate : a.createdAt;
      final db = b.doneDate.isNotEmpty ? b.doneDate : b.createdAt;
      return db.compareTo(da);
    });
    return _MachineBundle(machine: machine, plans: plans, logs: logs);
  }

  void _reload() => setState(() => _future = _load());
  /// تشغيل/إيقاف فوري: مفيش أي dialog في الطريق. الحالة بتتقلب على الشاشة
  /// في نفس اللحظة (optimistic)، والطلب يروح للسيرفر، وبعدها بنقرأ الماكينة
  /// تاني ونتأكد إن الحالة اتغيرت فعلًا.
  /// عقد السيرفر: `status` قيمتها `running` أو `down` بس، و409 `no_change`
  /// معناها إنها هي هي أصلًا.
  Future<void> _setStatus(Machine m, String status) async {
    final api = ref.read(apiClientProvider);
    final wanted = status;
    setState(() {
      _optimistic = Machine(
        id: m.id,
        name: m.name,
        type: m.type,
        status: wanted,
        count: m.count,
        unit: m.unit,
        pmIntervalDays: m.pmIntervalDays,
        lastServiceAt: m.lastServiceAt,
        nextDueAt: m.nextDueAt,
      );
    });
    String? err;
    try {
      await api.post('/machines/status', body: {'id': m.id, 'status': wanted});
    } catch (e) {
      final msg = '$e';
      if (!msg.contains('no_change') && !msg.contains('changed')) err = msg;
    }
    final okNow = await _confirmStatus(m.id, wanted);
    if (!mounted) return;
    setState(() => _optimistic = null);
    _reload();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(okNow
          ? (wanted == 'running' ? 'الماكينة اشتغلت' : 'الماكينة اتوقفت')
          : (err != null ? 'تعذر تغيير الحالة: $err' : 'الحالة ما اتغيرتش على السيرفر')),
      duration: const Duration(seconds: 6),
    ));
  }

  Future<bool> _confirmStatus(String id, String wanted) async {
    try {
      final raw = await ref.read(apiClientProvider).get('/machines');
      final list = (raw is Map ? (raw['machines'] ?? raw['items']) : raw) as List? ?? const [];
      for (final it in list.whereType<Map>()) {
        if ('${it['id']}' == id) return '${it['status'] ?? ''}'.toLowerCase() == wanted;
      }
    } catch (_) {}
    return false;
  }

  /// تنفيذ مبكر لصيانة مجدولة — من كارت الماكينة.
  /// عقد السيرفر: `POST /pm/schedules/done` بـ`id` و`notes` و`done_date`
  /// (مفيش شرط إنها مستحقة). بيسجل سطر صيانة وقائية، بيقدّم `next_due`،
  /// وبيعمل تقرير صيانة بيدخل دورة الاعتماد.
  Future<void> _executeEarly(PmSchedule p) async {
    final notes = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تنفيذ مبكر'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${p.title} · ${p.machineName}', style: const TextStyle(fontSize: 12, color: GhazlTheme.muted)),
              const SizedBox(height: 4),
              Text('الموعد الأصلي: ${p.nextDue}', style: const TextStyle(fontSize: 12, color: GhazlTheme.muted)),
              const SizedBox(height: 8),
              TextField(
                controller: notes,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'تفاصيل التنفيذ المبكر'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => closeDialog(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => closeDialog(ctx, true), child: const Text('تم التنفيذ')),
        ],
      ),
    );
    final txt = notes.text.trim();
    notes.dispose();
    if (ok != true) return;
    if (txt.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اكتب تفاصيل التنفيذ')));
      return;
    }
    try {
      final res = await ref.read(apiClientProvider).post('/pm/schedules/done', body: {
        'id': p.id,
        'notes': txt.length > 1800 ? txt.substring(0, 1800) : txt,
        'done_date': DateTime.now().toIso8601String().substring(0, 10),
      });
      final nd = res is Map ? '${res['next_due'] ?? ''}' : '';
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(nd.isEmpty
            ? 'اتسجل التنفيذ المبكر والتقرير دخل الاعتماد'
            : 'اتسجل التنفيذ المبكر · الموعد الجاي $nd · التقرير دخل الاعتماد'),
        duration: const Duration(seconds: 5),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تسجيل التنفيذ المبكر: $e'), duration: const Duration(seconds: 6)),
      );
    }
  }

  /// تعديل النمرة من بطاقة الماكينة نفسها.
  /// عقد السيرفر: `POST /machines/update` بالحقل `yarn_count` (رقم 0..100000)
  /// **مع** `yarn_unit` إجباري (Ne/Nm/tex/dtex/denier/ktex). لو الحقل غلط
  /// السيرفر بيرد 200 من غير تغيير — فبنتأكد بعد الحفظ إن القيمة اتغيرت.
  Future<void> _editCount(Machine m) async {
    final units = ['Ne', 'Nm', 'tex', 'dtex', 'denier', 'ktex'];
    final c = TextEditingController(text: (m.count ?? '').replaceAll('.0', ''));
    String unit = (m.unit ?? '').trim();
    if (!units.contains(unit)) unit = 'Ne';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setSt) => AlertDialog(
          title: const Text('نمرة الماكينة'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: c,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'النمرة (yarn count)', hintText: 'مثال: 30'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: unit,
                decoration: const InputDecoration(labelText: 'الوحدة (yarn unit)'),
                items: [for (final u in units) DropdownMenuItem(value: u, child: Text(u))],
                onChanged: (v) => setSt(() => unit = v ?? 'Ne'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => closeDialog(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => closeDialog(ctx, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    final val = c.text.trim();
    if (ok != true) {
      c.dispose();
      return;
    }
    final n = double.tryParse(val);
    c.dispose();
    if (n == null || n <= 0 || n > 100000) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('النمرة لازم رقم أكبر من صفر وأقل من 100000')),
      );
      return;
    }
    String? err;
    try {
      await ref.read(apiClientProvider).post('/machines/update', body: {
        'id': m.id,
        'yarn_count': n,
        'yarn_unit': unit,
      });
    } catch (e) {
      err = '$e';
    }
    final saved = err == null && await _confirmCount(m.id, n, unit);
    if (!mounted) return;
    if (saved) {
      // الكاش كان بيمنع الكروت والملخص إنهم يشوفوا النمرة الجديدة.
      await ApiCache.clearAll(['machines', 'pm_schedules', 'maint_kpi']);
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('النمرة اتحفظت ($val $unit)')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(err != null
            ? 'تعذر حفظ النمرة: $err'
            : 'السيرفر قبل الطلب بس النمرة ما اتغيرتش'),
        duration: const Duration(seconds: 6),
      ));
    }
  }

  Future<bool> _confirmCount(String id, double val, String unit) async {
    try {
      final raw = await ref.read(apiClientProvider).get('/machines');
      final list = (raw is Map ? (raw['machines'] ?? raw['items']) : raw) as List? ?? const [];
      for (final it in list.whereType<Map>()) {
        if ('${it['id']}' == id) {
          final got = double.tryParse('${it['yarn_count'] ?? it['count'] ?? ''}');
          final gu = '${it['yarn_unit'] ?? ''}'.trim();
          return got != null && (got - val).abs() < 0.001 && (gu.isEmpty || gu == unit);
        }
      }
    } catch (_) {}
    return false;
  }


  Future<void> _addLog(Machine m) async {
    var items = <(String, String)>[];
    try {
      final raw = await ref.read(apiClientProvider).get('/items');
      if (raw is List) {
        items = [
          for (final it in raw.whereType<Map>())
            ((it['id'] ?? '').toString(), (it['name'] ?? '').toString()),
        ];
      }
    } catch (_) {}
    if (!mounted) return;
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _LogDialog(items: items, showRing: m.type == 'spinning'),
    );
    if (res == null) return;
    try {
      await ref.read(apiClientProvider).post('/machines/log', body: {
        'machine_id': m.id,
        ...res,
      });
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتسجلت الصيانة')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  // ---------- الصيانات المجدولة (إضافة/تعديل/حذف) ----------

  Future<void> _addPlan(Machine? m) async {
    if (m == null) return;
    final res = await _planDialog(machineId: m.id, machineName: m.name);
    if (res == null) return;
    try {
      await ref.read(apiClientProvider).post('/pm/schedules', body: {
        'machine_id': m.id,
        ...res,
      });
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتضافت الصيانة المجدولة')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _editPlan(PmSchedule p) async {
    final res = await _planDialog(
      machineId: p.machineId,
      machineName: p.machineName,
      plan: p,
    );
    if (res == null) return;
    try {
      await ref.read(apiClientProvider).post('/pm/schedules/update', body: {
        'id': p.id,
        ...res,
      });
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتعدلت الصيانة')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _deletePlan(PmSchedule p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('حذف الصيانة المجدولة'),
        content: Text('هتحذف «${p.title}» من ${p.machineName}. متأكد؟'),
        actions: [
          TextButton(onPressed: () => closeDialog(_, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: GhazlTheme.danger),
            onPressed: () => closeDialog(_, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(apiClientProvider).post('/pm/schedules/delete', body: {'id': p.id});
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتحذفت الصيانة')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  /// نافذة إضافة/تعديل صيانة مجدولة: النوع، أول موعد، التكرار، التنبيه.
  Future<Map<String, dynamic>?> _planDialog({
    required String machineId,
    required String machineName,
    PmSchedule? plan,
  }) async {
    final title = TextEditingController(text: plan?.title ?? '');
    final interval = TextEditingController(text: '${plan?.intervalDays ?? 30}');
    final remind = TextEditingController(text: '${plan?.remindDays ?? 3}');
    final checklist = TextEditingController(text: (plan?.checklist ?? const <String>[]).join('\n'));
    DateTime nextDue = DateTime.now().add(const Duration(days: 30));
    if (plan != null && plan.nextDue.length >= 10) {
      final parsed = DateTime.tryParse(plan.nextDue.substring(0, 10));
      if (parsed != null) nextDue = parsed;
    }
    String? err;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) {
          String ds() =>
              '${nextDue.year.toString().padLeft(4, '0')}-${nextDue.month.toString().padLeft(2, '0')}-${nextDue.day.toString().padLeft(2, '0')}';
          return AlertDialog(
            title: Text(plan == null ? 'إضافة صيانة مجدولة' : 'تعديل الصيانة'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(machineName, style: const TextStyle(fontSize: 12, color: GhazlTheme.muted)),
                  const SizedBox(height: 8),
                  TextField(controller: title, decoration: const InputDecoration(labelText: 'النوع / اسم الصيانة')),
                  const SizedBox(height: 8),
                  TextField(
                    controller: interval,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'التكرار كل كام يوم'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: remind,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'تنبيه قبل كام يوم'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: checklist,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'قائمة الفحص (بند في كل سطر)',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: Text('أول موعد: ${ds()}')),
                      TextButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: c,
                            initialDate: nextDue,
                            firstDate: DateTime.now().subtract(const Duration(days: 365)),
                            lastDate: DateTime.now().add(const Duration(days: 3650)),
                          );
                          if (picked != null) setSt(() => nextDue = picked);
                        },
                        child: const Text('اختار'),
                      ),
                    ],
                  ),
                  if (err != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(err!, style: const TextStyle(fontSize: 11.5, color: GhazlTheme.danger)),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => closeDialog(c, null), child: const Text('إلغاء')),
              FilledButton(
                onPressed: () {
                  final t = title.text.trim();
                  final iv = int.tryParse(interval.text.trim());
                  if (t.isEmpty || iv == null || iv < 1) {
                    setSt(() => err = 'اكتب النوع وعدد أيام صحيحة');
                    return;
                  }
                  final ds2 =
                      '${nextDue.year.toString().padLeft(4, '0')}-${nextDue.month.toString().padLeft(2, '0')}-${nextDue.day.toString().padLeft(2, '0')}';
                  final items = checklist.text
                      .split('\n')
                      .map((e) => e.trim())
                      .where((e) => e.isNotEmpty)
                      .toList();
                  Navigator.of(c).pop(<String, dynamic>{
                    'title': t,
                    'next_due': ds2,
                    'interval_days': iv,
                    'remind_days': int.tryParse(remind.text.trim()) ?? 3,
                    'checklist': items,
                  });
                },
                child: Text(plan == null ? 'إضافة' : 'حفظ'),
              ),
            ],
          );
        },
      ),
    );
    title.dispose();
    interval.dispose();
    remind.dispose();
    checklist.dispose();
    return result;
  }



  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    final canEdit = me?.canMaintain ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('بطاقة الماكينة')),
      backgroundColor: GhazlTheme.bg,
      body: FutureBuilder<_MachineBundle>(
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
                    const SizedBox(height: 8),
                    OutlinedButton(onPressed: _reload, child: const Text('جرّب تاني')),
                  ],
                ),
              ),
            );
          }
          final data = snap.data!;
          final m = _optimistic ?? data.machine;
          if (m == null) return const Center(child: Text('الماكينة غير موجودة'));
          final down = m.status == 'down';
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(m.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: (down ? GhazlTheme.danger : Colors.green).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                down ? 'متوقفة' : 'شغالة',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: down ? GhazlTheme.danger : Colors.green.shade800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text('النوع: ${m.typeLabel}', style: const TextStyle(fontSize: 12, color: GhazlTheme.muted)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Text('النمرة: ', style: TextStyle(fontSize: 12.5, color: GhazlTheme.muted)),
                            Text(
                              (m.count ?? '').trim().isEmpty
                                  ? 'غير محددة'
                                  : '${(m.count ?? '').replaceAll('.0', '')}${(m.unit ?? '').trim().isEmpty ? '' : ' ${m.unit}'}',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                            ),
                            if (canEdit) ...[
                              const SizedBox(width: 6),
                              InkWell(
                                onTap: () => _editCount(m),
                                borderRadius: BorderRadius.circular(8),
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(Icons.edit_outlined, size: 16, color: GhazlTheme.navy),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (m.pmIntervalDays != null)
                          Text('الصيانة الوقائية كل ${m.pmIntervalDays} يوم',
                              style: const TextStyle(fontSize: 12, color: GhazlTheme.muted)),
                        if (canEdit) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _setStatus(m, down ? 'running' : 'down'),
                                  icon: Icon(down ? Icons.play_arrow : Icons.pause, size: 18),
                                  label: Text(down ? 'تشغيل' : 'إيقاف'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(backgroundColor: GhazlTheme.navy),
                                  onPressed: () => _addLog(m),
                                  icon: const Icon(Icons.build, size: 18),
                                  label: const Text('تسجيل صيانة'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Expanded(child: _SectionTitle('الصيانات المجدولة')),
                    TextButton.icon(
                      onPressed: () => _addPlan(data.machine),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('إضافة صيانة', style: TextStyle(fontSize: 11.5)),
                    ),
                  ],
                ),
                if (data.plans.isEmpty)
                  const _Empty('مفيش صيانات مجدولة مسجلة للماكينة')
                else
                  for (final p in data.plans)
                    Card(
                      child: ListTile(
                        dense: true,
                        leading: Icon(
                          p.overdue ? Icons.error_outline : Icons.event_available,
                          color: p.overdue ? GhazlTheme.danger : GhazlTheme.navy,
                        ),
                        title: Text(p.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                        subtitle: Text('${p.nextDue} · ${p.intervalLabel} · ${p.dueLabel}',
                            style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (canEdit)
                              IconButton(
                                tooltip: 'تنفيذ مبكر',
                                icon: const Icon(Icons.playlist_add_check, size: 19, color: Colors.green),
                                onPressed: () => _executeEarly(p),
                              ),
                            IconButton(
                              tooltip: 'تعديل الصيانة',
                              icon: const Icon(Icons.edit_outlined, size: 19),
                              onPressed: () => _editPlan(p),
                            ),
                            IconButton(
                              tooltip: 'حذف الصيانة',
                              icon: const Icon(Icons.delete_outline, size: 19, color: GhazlTheme.danger),
                              onPressed: () => _deletePlan(p),
                            ),
                          ],
                        ),
                      ),
                    ),
                const SizedBox(height: 14),
                const _SectionTitle('سجل الصيانات'),
                if (data.logs.isEmpty)
                  const _Empty('مفيش صيانات مسجلة')
                else
                  for (final l in data.logs)
                    Card(
                      child: ListTile(
                        dense: true,
                        onTap: () => showLogDetail(context, l),
                        trailing: const Icon(Icons.chevron_left, size: 18, color: GhazlTheme.muted),
                        leading: Icon(
                          l.kind == 'pm' ? Icons.check_circle_outline : Icons.warning_amber_rounded,
                          color: l.kind == 'pm' ? GhazlTheme.navy : GhazlTheme.danger,
                        ),
                        title: Text('${l.kindLabel} — ${l.dateLabel}',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          '${l.ringNo.isNotEmpty ? 'دبلة ${l.ringNo} · ' : ''}${l.notes}${l.downtimeHours != null ? ' · توقف ${l.downtimeHours} س' : ''}',
                          style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted),
                        ),
                      ),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MachineBundle {
  _MachineBundle({required this.machine, required this.plans, required this.logs});
  final Machine? machine;
  final List<PmSchedule> plans;
  final List<MaintLog> logs;
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6, right: 4),
        child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: GhazlTheme.ink)),
      );
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(text, style: const TextStyle(fontSize: 12, color: GhazlTheme.muted)),
      );
}

class _LogDialog extends StatefulWidget {
  const _LogDialog({required this.items, required this.showRing});

  /// أصناف المخزن اللي ممكن تتستهلك كقطعة غيار.
  final List<(String, String)> items;
  final bool showRing;

  @override
  State<_LogDialog> createState() => _LogDialogState();
}

class _LogDialogState extends State<_LogDialog> {
  static const _kinds = [('pm', 'صيانة وقائية'), ('breakdown', 'عطل'), ('repair', 'إصلاح')];
  final _notes = TextEditingController();
  final _downtime = TextEditingController();
  final _partQty = TextEditingController();
  final _ringNo = TextEditingController();
  final _ringQty = TextEditingController();
  String _kind = 'pm';
  String? _partId;
  String? _error;

  @override
  void dispose() {
    _notes.dispose();
    _downtime.dispose();
    _partQty.dispose();
    _ringNo.dispose();
    _ringQty.dispose();
    super.dispose();
  }

  void _save() {
    final notes = _notes.text.trim();
    if (notes.isEmpty) {
      setState(() => _error = 'اكتب تفاصيل الصيانة');
      return;
    }
    final dt = _downtime.text.trim();
    if (_kind != 'pm' && dt.isEmpty) {
      setState(() => _error = 'ساعات التوقف مطلوبة للعطل/الإصلاح');
      return;
    }
    final pq = _partQty.text.trim();
    if (_partId != null && pq.isEmpty) {
      setState(() => _error = 'اكتب كمية قطعة الغيار المستهلكة');
      return;
    }
    closeDialog(context, {
      'kind': _kind,
      'notes': notes,
      if (dt.isNotEmpty) 'downtime_hours': double.tryParse(dt),
      if (_partId != null) 'part_item_id': _partId,
      if (_partId != null && pq.isNotEmpty) 'part_qty': double.tryParse(pq),
      if (_ringNo.text.trim().isNotEmpty) 'ring_no': _ringNo.text.trim(),
      if (_ringQty.text.trim().isNotEmpty) 'ring_qty': double.tryParse(_ringQty.text.trim()),
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تسجيل صيانة'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButton<String>(
              value: _kind,
              isExpanded: true,
              items: [for (final k in _kinds) DropdownMenuItem(value: k.$1, child: Text(k.$2))],
              onChanged: (v) => setState(() => _kind = v ?? 'pm'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _notes,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'التفاصيل'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _downtime,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'ساعات التوقف'),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _partId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'قطعة غيار مستهلكة (اختياري)'),
              items: [
                const DropdownMenuItem(value: null, child: Text('بدون قطعة غيار', style: TextStyle(fontSize: 13))),
                for (final it in widget.items)
                  DropdownMenuItem(value: it.$1, child: Text(it.$2, style: const TextStyle(fontSize: 13))),
              ],
              onChanged: (v) => setState(() => _partId = v),
            ),
            if (_partId != null)
              TextField(
                controller: _partQty,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'كمية القطعة'),
              ),
            if (widget.showRing) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _ringNo,
                decoration: const InputDecoration(labelText: 'رقم الترافلر (حلقة الغزل)'),
              ),
              TextField(
                controller: _ringQty,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'عدد الترافلر المستخدمة'),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: GhazlTheme.danger, fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => closeDialog(context), child: const Text('إلغاء')),
        FilledButton(onPressed: _save, child: const Text('حفظ')),
      ],
    );
  }
}
