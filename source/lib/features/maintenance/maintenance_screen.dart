import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/api_cache.dart';
import '../../core/natural_sort.dart';
import '../../core/export_service.dart';
import '../../core/session.dart';
import '../../core/time_fmt.dart';
import '../../data/models/machine.dart';
import '../../data/models/maintenance.dart';
import 'log_detail_sheet.dart';
import '../../app/ui.dart';

/// شاشة الصيانة الحقيقية بأربع تبويبات: النهاردة، الخطط الوقائية، أوامر الشغل، السجل.
class MaintenanceScreen extends ConsumerStatefulWidget {
  const MaintenanceScreen({super.key, this.initialTab = 0, this.initialFilter = ''});

  final int initialTab;

  /// فلتر ابتدائي للخطط (مثلاً overdue من كارت «صيانة متأخرة»).
  final String initialFilter;

  @override
  ConsumerState<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends ConsumerState<MaintenanceScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this, initialIndex: widget.initialTab);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: Colors.white,
          child: TabBar(
            controller: _tabs,
            labelColor: GhazlTheme.navy,
            unselectedLabelColor: GhazlTheme.muted,
            indicatorColor: GhazlTheme.navy,
            labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            tabs: const [
              Tab(text: 'النهاردة'),
              Tab(text: 'الخطط'),
              Tab(text: 'أوامر الشغل'),
              Tab(text: 'السجل'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              const _TodayTab(),
              _PlansTab(filter: widget.initialFilter),
              const _OrdersTab(),
              const _LogsTab(),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------- helpers ----------------------------

Widget _errorBox(String message, VoidCallback onRetry) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, color: GhazlTheme.danger),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: GhazlTheme.danger, fontSize: 12.5)),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: onRetry, child: const Text('جرّب تاني')),
          ],
        ),
      ),
    );

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.label, required this.value, this.tone = GhazlTheme.navy});
  final String label;
  final String value;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            children: [
              Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: tone)),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 10.5, color: GhazlTheme.muted), textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _confirmDone(BuildContext context, WidgetRef ref, PmSchedule p, {VoidCallback? onDone}) async {
  final notes = TextEditingController();
  final downtime = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text('تنفيذ: ${p.title}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('الماكينة: ${p.machineName}', style: const TextStyle(fontSize: 12, color: GhazlTheme.muted)),
            const SizedBox(height: 8),
            TextField(
              controller: notes,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'تفاصيل التنفيذ'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: downtime,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'ساعات التوقف (اختياري)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => closeDialog(_, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => closeDialog(_, true), child: const Text('تم التنفيذ')),
      ],
    ),
  );
  final body = {
    'id': p.id,
    'notes': notes.text.trim(),
    if (downtime.text.trim().isNotEmpty) 'downtime_hours': double.tryParse(downtime.text.trim()),
  };
  notes.dispose();
  downtime.dispose();
  if (ok != true) return;
  if ((body['notes'] as String).isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اكتب تفاصيل التنفيذ')));
    }
    return;
  }
  try {
    final res = await ref.read(apiClientProvider).post('/pm/schedules/done', body: body);
    final nd = res is Map ? '${res['next_due'] ?? ''}' : '';
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(nd.isEmpty
            ? 'اتسجل التنفيذ واتقدّم الموعد الجاي'
            : 'اتسجل التنفيذ · الموعد الجاي $nd'),
      ));
      // تحديث الشاشة بعد الحفظ — كانت بتفضل زي ما هي.
      onDone?.call();
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تسجيل التنفيذ: $e'), duration: const Duration(seconds: 6)),
      );
    }
  }
}

// ---------------------------- tab 1: today ----------------------------

class _TodayTab extends ConsumerStatefulWidget {
  const _TodayTab();

  @override
  ConsumerState<_TodayTab> createState() => _TodayTabState();
}

class _TodayTabState extends ConsumerState<_TodayTab> {
  late Future<({MaintKpi? kpi, List<PmSchedule> plans})> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  bool _refreshing = false;

  Future<({MaintKpi? kpi, List<PmSchedule> plans})> _load() async {
    final api = ref.read(apiClientProvider);
    final cachedKpi = await ApiCache.read('maint_kpi');
    final cachedPlans = await ApiCache.read('pm_schedules');
    if (cachedKpi != null && cachedPlans != null) {
      final parsed = _parseBundle(cachedKpi, cachedPlans);
      if (!_refreshing) {
        _refreshing = true;
        Future<void>(() async {
          try {
            final k = await api.get('/maintenance/kpi');
            final raw = await api.get('/pm/schedules');
            await ApiCache.write('maint_kpi', k);
            await ApiCache.write('pm_schedules', raw);
            if (mounted) setState(() => _future = Future.value(_parseBundle(k, raw)));
          } catch (_) {} finally {
            _refreshing = false;
          }
        });
      }
      return parsed;
    }
    dynamic kRaw;
    try {
      kRaw = await api.get('/maintenance/kpi');
      await ApiCache.write('maint_kpi', kRaw);
    } catch (_) {}
    final raw = await api.get('/pm/schedules');
    await ApiCache.write('pm_schedules', raw);
    return _parseBundle(kRaw, raw);
  }

  ({MaintKpi? kpi, List<PmSchedule> plans}) _parseBundle(dynamic k, dynamic raw) {
    MaintKpi? kpi;
    if (k is Map<String, dynamic>) kpi = MaintKpi.fromJson(k);
    final plans = ((raw is Map ? raw['schedules'] : raw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PmSchedule.fromJson)
        .toList();
    plans.sort((a, b) => compareMachineNames(a.machineName, b.machineName));
    return (kpi: kpi, plans: plans);
  }

  void _reload() => setState(() => _future = _load());

  /// آخر خطط اتحمّلت — بنستخدمها عشان نمنع تنزيل ملف فاضي من غير تفسير.
  List<PmSchedule> _lastPlans = const [];

  /// بيرجع نص لو التنزيل لازم يتوقف، أو null يكمل.
  String? _exportBlockReason(String kind) {
    final due = _lastPlans
        .where((p) => p.overdue || p.daysLeft <= 0 || p.dueSoon)
        .toList();
    if (kind == 'due' && due.isEmpty) {
      return 'مفيش صيانات مستحقة أو متأخرة دلوقتي — مفيش حاجة تتنزّل';
    }
    if (kind == 'pm' && _lastPlans.isEmpty) {
      return 'مفيش خطط صيانة مسجّلة — مفيش حاجة تتنزّل';
    }
    if (kind == 'wo' && _lastPlans.isEmpty) {
      // أوامر الشغل مش بتتحمّل في الشاشة دي؛ بنسيب السيرفر يقرر.
      return null;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = ref.watch(sessionProvider).value?.canMaintain ?? false;
    return FutureBuilder<({MaintKpi? kpi, List<PmSchedule> plans})>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) return _errorBox('${snap.error}', _reload);
        final data = snap.data!;
        final due = data.plans.where((p) => p.overdue || p.dueSoon).toList();
        final kpi = data.kpi;
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            children: [
              if (kpi != null) ...[
                Row(
                  children: [
                    _KpiCard(label: 'ماكينات', value: '${kpi.machines}'),
                    const SizedBox(width: 8),
                    _KpiCard(
                      label: 'توقف ٣٠ يوم (ساعة)',
                      value: kpi.downtimeHours.toStringAsFixed(1),
                      tone: GhazlTheme.danger,
                    ),
                    const SizedBox(width: 8),
                    _KpiCard(
                      label: 'إتاحية %',
                      value: kpi.availabilityPct == null ? '—' : '${kpi.availabilityPct}',
                      tone: Colors.green.shade700,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _KpiCard(label: 'متأخرة', value: '${kpi.overdue}', tone: GhazlTheme.danger),
                    const SizedBox(width: 8),
                    _KpiCard(label: 'مستحقة النهاردة', value: '${kpi.dueToday}'),
                    const SizedBox(width: 8),
                    _KpiCard(label: 'إجمالي المستحق', value: '${kpi.dueTotal}'),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              Text('مستحق النهاردة (${due.length})',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: GhazlTheme.ink)),
              const SizedBox(height: 6),
              if (due.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 18),
                  child: Text('مفيش صيانات مستحقة النهاردة', style: TextStyle(fontSize: 12, color: GhazlTheme.muted)),
                )
              else
                for (final p in due)
                  Card(
                    child: ListTile(
                      leading: Icon(
                        p.overdue ? Icons.error_outline : Icons.schedule,
                        color: p.overdue ? GhazlTheme.danger : GhazlTheme.navy,
                      ),
                      title: Text('${p.machineName} — ${p.title}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      subtitle: Text('${p.nextDue} · ${p.dueLabel}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: p.overdue ? GhazlTheme.danger : GhazlTheme.muted,
                          )),
                      trailing: canEdit
                          ? FilledButton(
                              style: FilledButton.styleFrom(backgroundColor: GhazlTheme.navy),
                              onPressed: () async {
                                await _confirmDone(context, ref, p);
                                _reload();
                              },
                              child: const Text('تم', style: TextStyle(fontSize: 11.5)),
                            )
                          : null,
                    ),
                  ),
              if (kpi != null && kpi.pareto.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('أكتر ماكينات توقفت (٣٠ يوم)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: GhazlTheme.ink)),
                const SizedBox(height: 6),
                for (final r in kpi.pareto.take(5))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(child: Text(r.name, style: const TextStyle(fontSize: 12))),
                        Text('${r.hours} س · ${r.jobs} مهمة',
                            style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------- tab 2: plans ----------------------------

class _PlansTab extends ConsumerStatefulWidget {
  const _PlansTab({this.filter = ''});

  final String filter;

  @override
  ConsumerState<_PlansTab> createState() => _PlansTabState();
}

class _PlansTabState extends ConsumerState<_PlansTab> {
  late Future<List<PmSchedule>> _future;
  /// بيانات الماكينات (النوع + النمرة) — بتتعرض على كارت الصيانة.
  Map<String, Machine> _machines = {};

  @override
  void initState() {
    super.initState();
    _future = _load();
    // لازم دايمًا، حتى لو الخطط جاية من الكاش، عشان كارت الصيانة يعرض النوع والنمرة.
    unawaited(_loadMachines());
  }

  bool _refreshing = false;

  Future<List<PmSchedule>> _load() async {
    final cached = await ApiCache.read('pm_schedules');
    if (cached != null) {
      final parsed = _parse(cached);
      if (parsed.isNotEmpty) {
        if (!_refreshing) {
          _refreshing = true;
          Future<void>(() async {
            try {
              final raw = await ref.read(apiClientProvider).get('/pm/schedules');
              await ApiCache.write('pm_schedules', raw);
              if (mounted) setState(() => _future = Future.value(_parse(raw)));
            } catch (_) {} finally {
              _refreshing = false;
            }
          });
        }
        return parsed;
      }
    }
    final raw = await ref.read(apiClientProvider).get('/pm/schedules');
    await ApiCache.write('pm_schedules', raw);
    unawaited(_loadMachines());
    return _parse(raw);
  }

  /// بتحمّل الماكينات مرة لكل فتح للتاب (النوع والنمرة).
  Future<void> _loadMachines() async {
    try {
      final raw = await ref.read(apiClientProvider).get('/machines');
      final list = ((raw is Map ? (raw['machines'] ?? raw['items']) : raw) as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Machine.fromJson)
          .toList();
      if (!mounted) return;
      setState(() => _machines = {for (final m in list) m.id: m});
    } catch (_) {}
  }

  List<PmSchedule> _parse(dynamic raw) {
    final rows = ((raw is Map ? raw['schedules'] : raw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PmSchedule.fromJson)
        .toList();
    rows.sort((a, b) => compareMachineNames(a.machineName, b.machineName));
    // نخزّن آخر خطط اتحمّلت عشان نمنع تنزيل ملف فاضي.
    _lastPlans = rows;
    return rows;
  }

  void _reload() => setState(() => _future = _load());

  /// آخر خطط اتحمّلت — بنستخدمها عشان نمنع تنزيل ملف فاضي من غير تفسير.
  List<PmSchedule> _lastPlans = const [];

  /// بيرجع نص لو التنزيل لازم يتوقف، أو null يكمل.
  String? _exportBlockReason(String kind) {
    final due = _lastPlans
        .where((p) => p.overdue || p.daysLeft <= 0 || p.dueSoon)
        .toList();
    if (kind == 'due' && due.isEmpty) {
      return 'مفيش صيانات مستحقة أو متأخرة دلوقتي — مفيش حاجة تتنزّل';
    }
    if (kind == 'pm' && _lastPlans.isEmpty) {
      return 'مفيش خطط صيانة مسجّلة — مفيش حاجة تتنزّل';
    }
    if (kind == 'wo' && _lastPlans.isEmpty) {
      // أوامر الشغل مش بتتحمّل في الشاشة دي؛ بنسيب السيرفر يقرر.
      return null;
    }
    return null;
  }

  Future<void> _addPlan() async {
    final machinesRaw = await ref.read(apiClientProvider).get('/machines');
    final machines = ((machinesRaw is Map ? machinesRaw['machines'] : machinesRaw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Machine.fromJson)
        .toList();
    if (!mounted) return;
    if (machines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أضف ماكينة الأول')));
      return;
    }
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _PlanDialog(machines: machines),
    );
    if (res == null) return;
    try {
      await ref.read(apiClientProvider).post('/pm/schedules', body: res);
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتضافت الخطة')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = ref.watch(sessionProvider).value?.canMaintain ?? false;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('الصيانة'), actions: [
        // قائمة واحدة بأسماء واضحة: كل زرار بينزّل اللي اسمه بيقوله.
        ExportMenuButton(
          api: ref.read(apiClientProvider),
          fallback: const {'due': 'pm'},
          onBefore: _exportBlockReason,
          items: const [
            (kind: 'due', label: 'الصيانات المستحقة والمتأخرة (Excel)'),
            (kind: 'wo', label: 'أوامر الشغل (Excel)'),
            (kind: 'pm', label: 'خطة الصيانة (Excel)'),
          ],
        ),
      ]),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: _addPlan,
              backgroundColor: GhazlTheme.navy,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('خطة'),
            )
          : null,
      body: FutureBuilder<List<PmSchedule>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) return _errorBox('${snap.error}', _reload);
          var plans = snap.data ?? const <PmSchedule>[];
          if (widget.filter == 'overdue') {
            plans = plans.where((p) => p.overdue).toList();
          } else if (widget.filter == 'due') {
            // «المستحق (متأخر + النهاردة)» = المتأخر + المستحق النهاردة + اللي بكرة (يوم واحد فاضل).
            plans = plans.where((p) => p.overdue || p.daysLeft == 0 || p.daysLeft == 1).toList();
          } else if (widget.filter == 'today') {
            // «مستحق النهاردة» = المستحق النهاردة + اللي باقي له يوم (بكرة)، من غير المتأخر.
            plans = plans.where((p) => !p.overdue && (p.daysLeft == 0 || p.daysLeft == 1)).toList();
          }
          if (plans.isEmpty) {
            final msg = switch (widget.filter) {
              'overdue' => 'مفيش صيانات متأخرة',
              'due' => 'مفيش صيانات مستحقة النهاردة أو متأخرة',
              'today' => 'مفيش صيانات مستحقة النهاردة',
              _ => 'مفيش خطط وقائية',
            };
            return Center(child: Text(msg));
          }
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
              itemCount: plans.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final p = plans[i];
                final m = _machines[p.machineId];
                final yarn = (m?.count ?? '').trim();
                final unit = (m?.unit ?? '').trim();
                final yarnTxt = yarn.isEmpty
                    ? 'غير محددة'
                    : '${yarn.replaceAll('.0', '')}${unit.isEmpty ? '' : ' $unit'}';
                final lastTxt = p.lastDoneAt.isEmpty ? 'مفيش تنفيذ مسجّل' : fmtDate(p.lastDoneAt);
                final period = p.intervalDays > 0 ? 'كل ${p.intervalDays} يوم' : p.intervalLabel;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(p.machineName,
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: (p.overdue ? GhazlTheme.danger : Colors.green).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(p.overdue
                                  ? (p.daysLeft < 0 ? 'متأخرة ${-p.daysLeft} يوم' : 'متأخرة')
                                  : p.dueLabel,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: p.overdue ? GhazlTheme.danger : Colors.green.shade800,
                                  )),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            _kv('النوع', m?.typeLabel ?? '—'),
                            _kv('النمرة', yarnTxt),
                            _kv('آخر تنفيذ', lastTxt),
                            _kv('المستحق', p.nextDue.isEmpty ? '—' : fmtDate(p.nextDue)),
                            _kv('الفترة', period),
                            _kv('نوع الصيانة', p.title),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            if (canEdit) ...[
                              Expanded(
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: GhazlTheme.navy,
                                    minimumSize: const Size(0, 36),
                                  ),
                                  onPressed: () async {
                                    await _confirmDone(context, ref, p);
                                    _reload();
                                  },
                                  icon: const Icon(Icons.check_circle_outline, size: 17),
                                  label: const Text('تسجيل التنفيذ', style: TextStyle(fontSize: 12)),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 36)),
                                  onPressed: () async {
                                    await context.push('/machines/${p.machineId}');
                                    // النمرة/البيانات ممكن تكون اتعدلت في البطاقة — بنحدّث الكروت.
                                    await ApiCache.clear('machines');
                                    await _loadMachines();
                                    _reload();
                                  },
                                  icon: const Icon(Icons.open_in_new, size: 16),
                                  label: const Text('بطاقة الماكينة', style: TextStyle(fontSize: 12)),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// سطر «اسم: قيمة» صغير على كارت الصيانة.
Widget _kv(String label, String value) {
  return RichText(
    text: TextSpan(
      style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted),
      children: [
        TextSpan(text: '$label: '),
        TextSpan(
          text: value,
          style: const TextStyle(color: GhazlTheme.ink, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class _PlanDialog extends StatefulWidget {
  const _PlanDialog({required this.machines});
  final List<Machine> machines;

  @override
  State<_PlanDialog> createState() => _PlanDialogState();
}

class _PlanDialogState extends State<_PlanDialog> {
  final _title = TextEditingController();
  final _interval = TextEditingController(text: '30');
  final _remind = TextEditingController(text: '3');
  late String _machineId = widget.machines.first.id;
  late DateTime _nextDue = DateTime.now().add(const Duration(days: 30));
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _interval.dispose();
    _remind.dispose();
    super.dispose();
  }

  String get _dateStr =>
      '${_nextDue.year.toString().padLeft(4, '0')}-${_nextDue.month.toString().padLeft(2, '0')}-${_nextDue.day.toString().padLeft(2, '0')}';

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _nextDue,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (picked != null) setState(() => _nextDue = picked);
  }

  void _save() {
    final title = _title.text.trim();
    final interval = int.tryParse(_interval.text.trim());
    if (title.isEmpty || interval == null || interval < 1) {
      setState(() => _error = 'اكتب اسم الخطة وعدد أيام صحيحة');
      return;
    }
    closeDialog(context, {
      'machine_id': _machineId,
      'title': title,
      'next_due': _dateStr,
      'interval_days': interval,
      'remind_days': int.tryParse(_remind.text.trim()) ?? 3,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('خطة صيانة وقائية'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButton<String>(
              value: _machineId,
              isExpanded: true,
              items: [for (final m in widget.machines) DropdownMenuItem(value: m.id, child: Text(m.name))],
              onChanged: (v) => setState(() => _machineId = v ?? _machineId),
            ),
            const SizedBox(height: 8),
            TextField(controller: _title, decoration: const InputDecoration(labelText: 'اسم الخطة')),
            const SizedBox(height: 8),
            TextField(
              controller: _interval,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'كل كام يوم'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _remind,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'تنبيه قبل كام يوم'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Text('أول موعد: ', style: TextStyle(fontSize: 12)),
                TextButton(onPressed: _pickDate, child: Text(_dateStr)),
              ],
            ),
            if (_error != null) Text(_error!, style: const TextStyle(color: GhazlTheme.danger, fontSize: 12)),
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

// ---------------------------- tab 3: work orders ----------------------------

class _OrdersTab extends ConsumerStatefulWidget {
  const _OrdersTab();

  @override
  ConsumerState<_OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends ConsumerState<_OrdersTab> {
  static const _filters = [
    ('open', 'مفتوحة'),
    ('in_progress', 'جاري'),
    ('done', 'منتهية'),
    ('', 'الكل'),
  ];
  String _status = 'open';
  late Future<List<WorkOrder>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<WorkOrder>> _load() async {
    final raw = await ref
        .read(apiClientProvider)
        .get('/work-orders', query: _status.isEmpty ? null : {'status': _status});
    final rows = ((raw is Map ? raw['orders'] : raw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(WorkOrder.fromJson)
        .toList();
    rows.sort((a, b) => compareMachineNames(a.machineName, b.machineName));
    return rows;
  }

  void _reload() => setState(() => _future = _load());

  /// آخر خطط اتحمّلت — بنستخدمها عشان نمنع تنزيل ملف فاضي من غير تفسير.
  List<PmSchedule> _lastPlans = const [];

  /// بيرجع نص لو التنزيل لازم يتوقف، أو null يكمل.
  String? _exportBlockReason(String kind) {
    final due = _lastPlans
        .where((p) => p.overdue || p.daysLeft <= 0 || p.dueSoon)
        .toList();
    if (kind == 'due' && due.isEmpty) {
      return 'مفيش صيانات مستحقة أو متأخرة دلوقتي — مفيش حاجة تتنزّل';
    }
    if (kind == 'pm' && _lastPlans.isEmpty) {
      return 'مفيش خطط صيانة مسجّلة — مفيش حاجة تتنزّل';
    }
    if (kind == 'wo' && _lastPlans.isEmpty) {
      // أوامر الشغل مش بتتحمّل في الشاشة دي؛ بنسيب السيرفر يقرر.
      return null;
    }
    return null;
  }

  Future<void> _act(WorkOrder w, String action) async {
    Map<String, dynamic> body = {'id': w.id, 'action': action};
    if (action == 'finish') {
      final notes = TextEditingController();
      final downtime = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text('إنهاء: ${w.title}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: notes,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'تفاصيل الإصلاح'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: downtime,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'ساعات التوقف'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => closeDialog(_, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => closeDialog(_, true), child: const Text('إنهاء')),
          ],
        ),
      );
      final n = notes.text.trim();
      final dt = downtime.text.trim();
      notes.dispose();
      downtime.dispose();
      if (ok != true) return;
      body = {
        ...body,
        'notes': n,
        if (dt.isNotEmpty) 'downtime_hours': double.tryParse(dt),
      };
    }
    try {
      await ref.read(apiClientProvider).post('/work-orders/act', body: body);
      if (!mounted) return;
      _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = ref.watch(sessionProvider).value?.canMaintain ?? false;
    return Column(
      children: [
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            children: [
              for (final f in _filters)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: ChoiceChip(
                    label: Text(f.$2, style: const TextStyle(fontSize: 12)),
                    selected: _status == f.$1,
                    onSelected: (_) {
                      setState(() {
                        _status = f.$1;
                        _future = _load();
                      });
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<WorkOrder>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) return _errorBox('${snap.error}', _reload);
              final orders = snap.data ?? const <WorkOrder>[];
              if (orders.isEmpty) return const Center(child: Text('مفيش أوامر شغل'));
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 90),
                  itemCount: orders.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final w = orders[i];
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text('${w.title} — ${w.machineName}',
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: (w.status == 'open' ? GhazlTheme.navy : Colors.grey).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(w.statusLabel, style: const TextStyle(fontSize: 10.5)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${w.kindLabel} · ${w.priorityLabel}'
                              '${w.assignee.isNotEmpty ? ' · ${w.assignee}' : ''}'
                              '${w.dueAt.isNotEmpty ? ' · تسليم ${w.dueAt}' : ''}',
                              style: TextStyle(
                                fontSize: 11,
                                color: w.overdue ? GhazlTheme.danger : GhazlTheme.muted,
                              ),
                            ),
                            if (w.notes.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(w.notes, style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                            ],
                            if (canEdit && w.isOpen)
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: Wrap(
                                  spacing: 6,
                                  children: [
                                    if (w.status == 'open')
                                      TextButton(
                                        onPressed: () => _act(w, 'start'),
                                        child: const Text('ابدأ', style: TextStyle(fontSize: 11.5)),
                                      ),
                                    TextButton(
                                      onPressed: () => _act(w, 'finish'),
                                      child: const Text('إنهاء', style: TextStyle(fontSize: 11.5)),
                                    ),
                                    TextButton(
                                      onPressed: () => _act(w, 'cancel'),
                                      child: const Text('إلغاء',
                                          style: TextStyle(fontSize: 11.5, color: GhazlTheme.danger)),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ---------------------------- tab 4: logs ----------------------------

class _LogsTab extends ConsumerStatefulWidget {
  const _LogsTab();

  @override
  ConsumerState<_LogsTab> createState() => _LogsTabState();
}

class _LogsTabState extends ConsumerState<_LogsTab> {
  late Future<List<MaintLog>> _future;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<MaintLog>> _load() async {
    final cached = await ApiCache.read('maint_logs');
    if (cached != null) {
      final list = (cached is Map ? cached['logs'] : cached) as List? ?? const [];
      final parsed = list.whereType<Map<String, dynamic>>().map(MaintLog.fromJson).toList();
      if (parsed.isNotEmpty) {
        if (!_refreshing) {
          _refreshing = true;
          Future<void>(() async {
            try {
              final raw = await ref.read(apiClientProvider).get('/machines/log');
              await ApiCache.write('maint_logs', raw);
              if (mounted) setState(() => _future = Future.value(_parse(raw)));
            } catch (_) {} finally {
              _refreshing = false;
            }
          });
        }
        return parsed;
      }
    }
    final raw = await ref.read(apiClientProvider).get('/machines/log');
    await ApiCache.write('maint_logs', raw);
    return _parse(raw);
  }

  List<MaintLog> _parse(dynamic raw) => ((raw is Map ? raw['logs'] : raw) as List? ?? const [])
      .whereType<Map<String, dynamic>>()
      .map(MaintLog.fromJson)
      .toList();

  void _reload() => setState(() => _future = _load());

  /// آخر خطط اتحمّلت — بنستخدمها عشان نمنع تنزيل ملف فاضي من غير تفسير.
  List<PmSchedule> _lastPlans = const [];

  /// بيرجع نص لو التنزيل لازم يتوقف، أو null يكمل.
  String? _exportBlockReason(String kind) {
    final due = _lastPlans
        .where((p) => p.overdue || p.daysLeft <= 0 || p.dueSoon)
        .toList();
    if (kind == 'due' && due.isEmpty) {
      return 'مفيش صيانات مستحقة أو متأخرة دلوقتي — مفيش حاجة تتنزّل';
    }
    if (kind == 'pm' && _lastPlans.isEmpty) {
      return 'مفيش خطط صيانة مسجّلة — مفيش حاجة تتنزّل';
    }
    if (kind == 'wo' && _lastPlans.isEmpty) {
      // أوامر الشغل مش بتتحمّل في الشاشة دي؛ بنسيب السيرفر يقرر.
      return null;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<MaintLog>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) return _errorBox('${snap.error}', _reload);
        final logs = snap.data ?? const <MaintLog>[];
        if (logs.isEmpty) return const Center(child: Text('مفيش سجل صيانات'));
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            itemCount: logs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final l = logs[i];
              return Card(
                child: ListTile(
                  dense: true,
                  onTap: () => showLogDetail(context, l),
                  trailing: const Icon(Icons.chevron_left, size: 18, color: GhazlTheme.muted),
                  leading: Icon(
                    l.kind == 'pm' ? Icons.check_circle_outline : Icons.warning_amber_rounded,
                    color: l.kind == 'pm' ? GhazlTheme.navy : GhazlTheme.danger,
                  ),
                  title: Text('${l.machineName} — ${l.kindLabel}',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    '${l.dateLabel} · ${l.createdByName}${l.ringNo.isNotEmpty ? ' · دبلة ${l.ringNo}' : ''}${l.downtimeHours != null ? ' · توقف ${l.downtimeHours} س' : ''}\n${l.notes}',
                    style: const TextStyle(fontSize: 11, color: GhazlTheme.muted),
                  ),
                  isThreeLine: true,
                ),
              );
            },
          ),
        );
      },
    );
  }
}
