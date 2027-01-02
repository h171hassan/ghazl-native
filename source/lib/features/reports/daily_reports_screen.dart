import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/api_client.dart';
import '../../core/export_service.dart';
import '../../core/session.dart';
import '../common/company_logo.dart';

/// تقارير يومية جاهزة: عام، إنتاج، جودة، صيانة، حالة المصنع.
/// المسارات على السيرفر: /reports/daily?type=&day= و /reports/daily/pdf?type=&day=
class DailyReportsScreen extends ConsumerStatefulWidget {
  const DailyReportsScreen({super.key});

  @override
  ConsumerState<DailyReportsScreen> createState() => _DailyReportsScreenState();
}

class _ReportKind {
  const _ReportKind(this.key, this.title, this.subtitle, this.icon, this.color);
  final String key;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
}

const _kinds = <_ReportKind>[
  _ReportKind('general', 'التقرير اليومي العام', 'كل الأقسام في تقرير واحد', Icons.assessment_outlined, Color(0xFF1D4E89)),
  _ReportKind('production', 'تقرير الإنتاج اليومي', 'الإنتاج والكفاءة والهالك', Icons.factory_outlined, Color(0xFF2B6CB0)),
  _ReportKind('quality', 'تقرير الجودة اليومي', 'الفحوص والعيوب والحالات', Icons.verified_outlined, Color(0xFF15803D)),
  _ReportKind('maintenance', 'تقرير الصيانة اليومي', 'المتأخرات والتنفيذ وساعات التوقف', Icons.build_outlined, Color(0xFFB45309)),
  _ReportKind('status', 'تقرير حالة المصنع', 'الماكينات الشغالة والمتوقفة والإتاحية', Icons.speed_outlined, Color(0xFF7C3AED)),
];

String _today() {
  final n = DateTime.now();
  return '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
}

class _DailyReportsScreenState extends ConsumerState<DailyReportsScreen> {
  String _date = _today();

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_date) ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
    );
    if (picked == null) return;
    setState(() {
      _date =
          '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    });
  }

  Future<void> _download(_ReportKind k) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await exportServerPdf(
        ref.read(apiClientProvider),
        '/reports/daily/pdf',
        filename: 'report-${k.key}-$_date',
        query: {'type': k.key, 'day': _date},
      );
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      messenger.showSnackBar(const SnackBar(content: Text('تعذر تنزيل التقرير')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('التقارير')),
      backgroundColor: GhazlTheme.bg,
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 2, 4, 8),
            child: CompanyHeader(subtitle: 'التقارير اليومية'),
          ),
          GhazlCard(
            child: Row(
              children: [
                const IconTile(icon: Icons.event, color: GhazlTheme.navy, size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('تاريخ التقرير',
                          style: TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                      Text(_date, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                TextButton(onPressed: _pickDate, child: const Text('تغيير')),
              ],
            ),
          ),
          const SizedBox(height: 10),
          GhazlCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const IconTile(icon: Icons.build_circle_outlined, color: Color(0xFF0F766E), size: 40),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text('تقرير الصيانة الوقائية',
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                          SizedBox(height: 2),
                          Text('كل قسم لوحده — الماكينات والنمر وميعاد الصيانة',
                              style: TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    onPressed: () => context.push('/reports/pm'),
                    icon: const Icon(Icons.visibility_outlined, size: 17),
                    label: const Text('عرض التقرير', style: TextStyle(fontSize: 11.5)),
                    style: TextButton.styleFrom(foregroundColor: GhazlTheme.navy),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          for (final k in _kinds)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GhazlCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IconTile(icon: k.icon, color: k.color, size: 40),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(k.title,
                                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 2),
                              Text(k.subtitle,
                                  style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Wrap(
                        spacing: 6,
                        children: [
                          TextButton.icon(
                            onPressed: () => context.push('/reports/daily/${k.key}?date=$_date'),
                            icon: const Icon(Icons.visibility_outlined, size: 17),
                            label: const Text('عرض التقرير', style: TextStyle(fontSize: 11.5)),
                            style: TextButton.styleFrom(foregroundColor: GhazlTheme.navy),
                          ),
                          TextButton.icon(
                            onPressed: () => _download(k),
                            icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                            label: const Text('تنزيل PDF', style: TextStyle(fontSize: 11.5)),
                            style: TextButton.styleFrom(foregroundColor: GhazlTheme.navy),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          GhazlCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('الإرسال اليومي',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: GhazlTheme.navy)),
                const SizedBox(height: 4),
                Text(
                  me?.isManager == true
                      ? 'التقارير دي بتتبعت تلقائيًا كل يوم على تليجرام للمدير.'
                      : 'التقارير بتتبعت تلقائيًا كل يوم على تليجرام لمدير الشركة.',
                  style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted, height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

/// أسماء الحقول اللي بترجع من السيرفر بالعربي.
const _labels = <String, String>{
  'day': 'اليوم',
  'date': 'التاريخ',
  'type': 'النوع',
  'kinds': 'التقارير',
  'reports': 'التقارير',
  'general': 'عام',
  'production': 'إنتاج',
  'quality': 'جودة',
  'maintenance': 'صيانة',
  'status': 'حالة المصنع',
  'total': 'الإجمالي',
  'count': 'العدد',
  'items': 'العناصر',
  'machines': 'الماكينات',
  'machines_total': 'إجمالي الماكينات',
  'running': 'شغالة',
  'stopped': 'متوقفة',
  'down': 'متوقفة',
  'idle': 'واقفة',
  'downtime_hours': 'ساعات التوقف',
  'availability_pct': 'نسبة الإتاحية',
  'availability': 'الإتاحية',
  'jobs': 'أوامر الشغل',
  'work_orders': 'أوامر الشغل',
  'open': 'مفتوح',
  'closed': 'مقفول',
  'done': 'منفّذ',
  'overdue': 'متأخر',
  'due_today': 'مستحق النهاردة',
  'due_total': 'إجمالي المستحق',
  'pm': 'صيانة دورية',
  'checks': 'الفحوص',
  'quality_checks': 'فحوص الجودة',
  'defects': 'العيوب',
  'cases': 'الحالات',
  'pass': 'مقبول',
  'fail': 'مرفوض',
  'production_qty': 'كمية الإنتاج',
  'qty': 'الكمية',
  'waste': 'الهالك',
  'waste_pct': 'نسبة الهالك',
  'efficiency': 'الكفاءة',
  'efficiency_pct': 'نسبة الكفاءة',
  'reports_sent': 'تقارير اتبعتت',
  'alerts': 'التنبيهات',
  'notes': 'الملاحظات',
  'summary': 'الملخص',
  'shifts': 'الورديات',
  'by_machine': 'بالماكينة',
  'by_type': 'بالنوع',
  'top_defects': 'أكتر العيوب',
  'name': 'الاسم',
  'machine': 'الماكينة',
  'machine_name': 'الماكينة',
  'code': 'الكود',
  'unit': 'الوحدة',
  'hours': 'ساعات',
  'value': 'القيمة',
  'status_text': 'الحالة',
  'note': 'ملاحظة',
};

String _label(String k) => _labels[k] ?? k.replaceAll('_', ' ');

String _val(Object? v) {
  if (v == null) return '—';
  if (v is bool) return v ? 'أيوه' : 'لأ';
  if (v is num) {
    if (v is double) {
      final s = v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1);
      return s;
    }
    return v.toString();
  }
  final s = v.toString();
  if (s.isEmpty) return '—';
  return s;
}

/// عرض تقرير يومي: نفس شكل التقرير الفني — أقسام وحقول مقروءة.
class DailyReportView extends ConsumerStatefulWidget {
  const DailyReportView({super.key, required this.kind, required this.date});
  final String kind;
  final String date;

  @override
  ConsumerState<DailyReportView> createState() => _DailyReportViewState();
}

class _DailyReportViewState extends ConsumerState<DailyReportView> {
  late Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final raw = await ref
        .read(apiClientProvider)
        .get('/reports/daily', query: {'type': widget.kind, 'day': widget.date});
    if (raw is! Map) return <String, dynamic>{};
    final map = Map<String, dynamic>.from(raw);
    // الرد ممكن يكون التقرير نفسه، أو {reports:{<type>: {...}}}، أو {report:{...}}.
    final reports = map['reports'];
    if (reports is Map && reports[widget.kind] is Map) {
      return Map<String, dynamic>.from(reports[widget.kind] as Map);
    }
    final report = map['report'];
    if (report is Map) return Map<String, dynamic>.from(report);
    final data = map['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    return map;
  }

  Future<void> _download(String title) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await exportServerPdf(
        ref.read(apiClientProvider),
        '/reports/daily/pdf',
        filename: 'report-${widget.kind}-${widget.date}',
        query: {'type': widget.kind, 'day': widget.date},
      );
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      messenger.showSnackBar(const SnackBar(content: Text('تعذر تنزيل التقرير')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final kind = _kinds.firstWhere((k) => k.key == widget.kind, orElse: () => _kinds.first);
    return Scaffold(
      appBar: AppBar(
        title: Text(kind.title),
        actions: [
          IconButton(
            tooltip: 'تنزيل PDF',
            onPressed: () => _download(kind.title),
            icon: const Icon(Icons.picture_as_pdf_outlined),
          ),
        ],
      ),
      backgroundColor: GhazlTheme.bg,
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            final err = snap.error;
            final msg = err is ApiException ? err.message : 'تعذر تحميل التقرير';
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(msg, textAlign: TextAlign.center,
                        style: const TextStyle(color: GhazlTheme.muted)),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => setState(() => _future = _load()),
                      child: const Text('جرّب تاني'),
                    ),
                  ],
                ),
              ),
            );
          }
          final data = snap.data ?? const <String, dynamic>{};
          final rows = <Widget>[
            GhazlCard(
              child: Row(
                children: [
                  IconTile(icon: kind.icon, color: kind.color, size: 40),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(kind.title,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(widget.date,
                            style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ];
          if (data.isEmpty) {
            rows.add(const GhazlCard(
              child: Text('مفيش بيانات للتقرير في اليوم ده',
                  style: TextStyle(fontSize: 12, color: GhazlTheme.muted)),
            ));
          } else {
            rows.addAll(_renderMap(data));
          }
          rows.add(const SizedBox(height: 40));
          return ListView(padding: const EdgeInsets.all(12), children: rows);
        },
      ),
    );
  }

  List<Widget> _renderMap(Map data) {
    final simple = <String, Object?>{};
    final complex = <String, Object?>{};
    data.forEach((k, v) {
      if (v is Map || v is List) {
        complex['$k'] = v;
      } else {
        simple['$k'] = v;
      }
    });
    final out = <Widget>[];
    if (simple.isNotEmpty) {
      out.add(GhazlCard(
        child: Column(
          children: [
            for (final e in simple.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(_label(e.key),
                          style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_val(e.value),
                          textAlign: TextAlign.end,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ));
    }
    for (final e in complex.entries) {
      out.add(const SizedBox(height: 10));
      final v = e.value;
      if (v is Map) {
        out.add(_sectionHeader(_label(e.key)));
        out.addAll(_renderMap(v));
      } else if (v is List) {
        out.add(_sectionHeader('${_label(e.key)} (${v.length})'));
        if (v.isEmpty) {
          out.add(const GhazlCard(
            child: Text('مفيش عناصر', style: TextStyle(fontSize: 12, color: GhazlTheme.muted)),
          ));
        }
        for (final item in v.take(60)) {
          if (item is Map) {
            final title = item['name'] ?? item['machine_name'] ?? item['title'] ?? item['code'] ?? '';
            final parts = item.entries
                .where((x) => x.value is! Map && x.value is! List && x.key != 'name')
                .map((x) => '${_label(x.key)}: ${_val(x.value)}')
                .take(6)
                .join(' · ');
            out.add(GhazlCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if ('$title'.isNotEmpty)
                    Text('$title',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                  if (parts.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(parts,
                        style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted, height: 1.5)),
                  ],
                ],
              ),
            ));
          } else {
            out.add(GhazlCard(
              child: Text(_val(item), style: const TextStyle(fontSize: 12.5)),
            ));
          }
          out.add(const SizedBox(height: 6));
        }
      }
    }
    return out;
  }

  Widget _sectionHeader(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 2),
        child: Text(title,
            style: const TextStyle(
                fontSize: 12.5, fontWeight: FontWeight.w800, color: GhazlTheme.navy)),
      );
}
