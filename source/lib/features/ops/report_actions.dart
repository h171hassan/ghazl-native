import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/api_client.dart';
import '../../core/export_service.dart';
import '../../core/session.dart';
import '../../core/time_fmt.dart';

/// أزرار «عرض التقرير» و«تنزيل PDF» جنب أي تقرير في البرنامج.
class ReportActions extends ConsumerStatefulWidget {
  const ReportActions({
    super.key,
    required this.row,
    required this.title,
    this.pdfPath,
    this.pdfQuery,
  });

  final Map<String, dynamic> row;
  final String title;
  final String? pdfPath;
  final Map<String, dynamic>? pdfQuery;

  @override
  ConsumerState<ReportActions> createState() => _ReportActionsState();
}

class _ReportActionsState extends ConsumerState<ReportActions> {
  bool _busy = false;

  Future<void> _pdf() async {
    final path = widget.pdfPath;
    if (path == null || _busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await exportServerPdf(
        ref.read(apiClientProvider),
        path,
        filename: 'report',
        query: widget.pdfQuery,
      );
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذر تنزيل الـPDF: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Wrap(
        alignment: WrapAlignment.end,
        spacing: 2,
        children: [
          TextButton.icon(
            onPressed: () => showReportDetail(context, widget.row, widget.title),
            icon: const Icon(Icons.visibility_outlined, size: 17),
            label: const Text('عرض التقرير', style: TextStyle(fontSize: 11.5)),
            style: TextButton.styleFrom(foregroundColor: GhazlTheme.navy, padding: const EdgeInsets.symmetric(horizontal: 8)),
          ),
          TextButton.icon(
            onPressed: widget.pdfPath == null || _busy ? null : _pdf,
            icon: _busy
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.picture_as_pdf_outlined, size: 17),
            label: const Text('تنزيل PDF', style: TextStyle(fontSize: 11.5)),
            style: TextButton.styleFrom(foregroundColor: GhazlTheme.navy, padding: const EdgeInsets.symmetric(horizontal: 8)),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// تقرير فني مقروء: عناوين عربية، قيم مترجمة، بدون معرّفات ولا JSON خام ولا ISO.
// ---------------------------------------------------------------------------

const Map<String, String> _labels = {
  'title': 'العنوان',
  'summary': 'الملخص',
  'kind': 'النوع',
  'type': 'النوع',
  'department': 'القسم',
  'dept': 'القسم',
  'shift': 'الوردية',
  'report_date': 'تاريخ التقرير',
  'count_date': 'تاريخ الجرد',
  'note_date': 'تاريخ الملاحظة',
  'created_at': 'تاريخ الإنشاء',
  'done_date': 'تاريخ التنفيذ',
  'machine_name': 'الماكينة',
  'machine_type': 'نوع الماكينة',
  'status': 'الحالة',
  'level': 'الأهمية',
  'body': 'النص',
  'notes': 'الملاحظات',
  'note': 'ملاحظة',
  'description': 'الوصف',
  'created_by_name': 'اللي عمله',
  'reviewed_by_name': 'اللي راجعه',
  'reviewed_at': 'تاريخ المراجعة',
  'approved_by_name': 'اللي اعتمده',
  'approved_at': 'تاريخ الاعتماد',
  'downtime_hours': 'ساعات التوقف',
  'count_ne': 'العدد',
  'kg': 'الكيلوجرام',
  'efficiency': 'الكفاءة',
  'breakage': 'التالف',
  'waste_kg': 'الهالك',
  'item_name': 'الصنف',
  'item_unit': 'الوحدة',
  'lot_no': 'اللوط',
  'warehouse_name': 'المخزن',
  'qty': 'الكمية',
  'quantity': 'الكمية',
  'unit': 'الوحدة',
  'test_name': 'الاختبار',
  'value': 'القيمة',
  'min_limit': 'الحد الأدنى',
  'max_limit': 'الحد الأعلى',
  'result': 'النتيجة',
  'product': 'الصنف',
  'location': 'المكان',
  'cause': 'السبب',
  'solution': 'العلاج',
  'severity': 'الخطورة',
  'parts': 'قطع الغيار',
  'attachments': 'المرفقات',
  'files': 'المرفقات',
  'photo': 'صورة',
  'author': 'صاحب الملاحظة',
};

const Map<String, String> _valueAr = {
  'maintenance': 'صيانة',
  'quality': 'جودة',
  'production': 'إنتاج',
  'stores': 'مخازن',
  'stock': 'مخازن',
  'technician': 'فنيين',
  'accounts': 'حسابات',
  'morning': 'وردية صباحية',
  'evening': 'وردية مسائية',
  'night': 'وردية ليلية',
  'approved': 'معتمد',
  'submitted': 'مستلم للمراجعة',
  'rejected': 'مرفوض',
  'draft': 'مسودة',
  'closed': 'مغلق',
  'open': 'مفتوح',
  'pending': 'قيد الانتظار',
  'done': 'تم',
  'pass': 'ناجح',
  'fail': 'راسب',
  'normal': 'عادي',
  'high': 'مرتفع',
  'critical': 'حرج',
  'low': 'منخفض',
  'pm': 'صيانة وقائية',
  'breakdown': 'عطل',
  'repair': 'إصلاح',
  'spinning': 'غزل',
  'drawing': 'سحب',
  'carding': 'كرد',
  'twisting': 'برم',
};

/// مفاتيح تقنية مش بتتعرض للمستخدم.
const Set<String> _hidden = {
  'id',
  'report_id',
  'machine_id',
  'schedule_id',
  'user_id',
  'company_id',
  'reviewed_by',
  'approved_by',
  'mgr_by',
  'mgr_at',
  'fields_json',
  'created_by',
  'conversation_id',
  'can_delete',
  'record_id',
};

const List<String> _order = [
  'title',
  'summary',
  'kind',
  'type',
  'department',
  'dept',
  'shift',
  'machine_name',
  'report_date',
  'count_date',
  'note_date',
  'done_date',
  'status',
  'level',
  'body',
  'notes',
  'note',
  'description',
  'downtime_hours',
  'count_ne',
  'kg',
  'efficiency',
  'breakage',
  'waste_kg',
  'item_name',
  'item_unit',
  'lot_no',
  'warehouse_name',
  'qty',
  'quantity',
  'test_name',
  'value',
  'min_limit',
  'max_limit',
  'result',
  'product',
  'location',
  'cause',
  'solution',
  'created_by_name',
  'created_at',
  'reviewed_by_name',
  'reviewed_at',
  'approved_by_name',
  'approved_at',
];

/// عرض التقرير كتقرير فني: أقسام، عناوين عربية، وقيم مترجمة.
Future<void> showReportDetail(BuildContext context, Map<String, dynamic> row, String title) {
  final doc = _ReportDoc.from(row, title);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => Directionality(
      textDirection: TextDirection.rtl,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        maxChildSize: 0.95,
        builder: (c2, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
          children: [
            Text(doc.heading,
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: GhazlTheme.navy)),
            const SizedBox(height: 2),
            if (doc.subtitle.isNotEmpty)
              Text(doc.subtitle, style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
            const SizedBox(height: 12),
            for (final sec in doc.sections) ...[
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Row(
                  children: [
                    Container(width: 3, height: 14, color: GhazlTheme.navy),
                    const SizedBox(width: 6),
                    Text(sec.title,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: GhazlTheme.navy)),
                  ],
                ),
              ),
              for (final line in sec.lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 120,
                        child: Text(line.$1,
                            style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                      ),
                      Expanded(
                        child: Text(line.$2,
                            style: const TextStyle(fontSize: 12.5, height: 1.45)),
                      ),
                    ],
                  ),
                ),
            ],
            if (doc.sections.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Text('مفيش تفاصيل مسجلة في التقرير ده',
                    style: TextStyle(fontSize: 12, color: GhazlTheme.muted)),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Section {
  _Section(this.title);
  final String title;
  final List<(String, String)> lines = [];
}

class _ReportDoc {
  _ReportDoc(this.heading, this.subtitle, this.sections);

  final String heading;
  final String subtitle;
  final List<_Section> sections;

  static _ReportDoc from(Map<String, dynamic> row, String fallbackTitle) {
    final data = <String, dynamic>{};
    row.forEach((k, v) {
      if (_hidden.contains(k)) return;
      if (v == null) return;
      final s = v.toString().trim();
      if (s.isEmpty || s == 'null' || s == '[]' || s == '{}') return;
      data[k] = v;
    });

    // العنوان: عنوان بشري مش معرّف.
    final dept = _ar(data['department'] ?? data['dept']);
    final shift = _ar(data['shift']);
    final date = _date(data['report_date'] ?? data['count_date'] ?? data['note_date'] ?? data['created_at']);
    var heading = (data['title'] ?? data['summary'] ?? '').toString().trim();
    if (heading.isEmpty || heading.startsWith('r_') || heading.startsWith('ml_')) {
      final parts = <String>[
        if (shift.isNotEmpty) 'تقرير $shift',
        if (heading.isEmpty && shift.isEmpty) 'تقرير',
      ];
      heading = parts.join(' ');
    }
    final subtitle = [if (dept.isNotEmpty) dept, if (date.isNotEmpty) date].join(' · ');

    final info = _Section('بيانات التقرير');
    final work = _Section('العمل اللي اتعمل');
    final parts = _Section('قطع الغيار');
    final stop = _Section('التوقف');
    final approval = _Section('الاعتماد والمراجعة');

    for (final key in _order) {
      if (!data.containsKey(key)) continue;
      final value = _value(key, data[key]);
      if (value.isEmpty) continue;
      final line = (_labels[key] ?? key, value);
      if (key.contains('reviewed') || key.contains('approved') || key == 'created_by_name' || key == 'created_at') {
        approval.lines.add(line);
      } else if (key == 'downtime_hours') {
        stop.lines.add(line);
      } else if (key == 'notes' || key == 'note' || key == 'body' || key == 'description') {
        work.lines.add(line);
      } else {
        info.lines.add(line);
      }
    }

    // أي حقل تاني مش في الترتيب — يتضاف في «بيانات التقرير» باسمه.
    data.forEach((k, v) {
      if (_order.contains(k)) return;
      if (k == 'parts' || k == 'attachments' || k == 'files') return;
      final value = _value(k, v);
      if (value.isEmpty) return;
      info.lines.add((_labels[k] ?? _humanKey(k), value));
    });

    // fields_json: بيتفكّك لسطور «اسم الحقل: القيمة».
    final fj = row['fields_json'];
    if (fj != null) {
      final items = _parseFields(fj);
      for (final e in items) {
        if (e.$2.trim().isEmpty) continue;
        if (e.$1.contains('رقم سجل') || e.$1.toLowerCase().contains('id')) continue;
        info.lines.add((e.$1, e.$2));
      }
    }

    // قطع الغيار والمرفقات.
    for (final k in ['parts', 'attachments', 'files']) {
      final v = row[k];
      if (v == null) continue;
      final list = v is List ? v : [v];
      for (final it in list) {
        if (it == null) continue;
        final s = it.toString().trim();
        if (s.isEmpty || s == '[]') continue;
        if (it is Map) {
          final name = (it['name'] ?? it['title'] ?? it['filename'] ?? '').toString();
          if (name.isEmpty) continue;
          parts.lines.add((k == 'parts' ? 'قطعة' : 'مرفق', name));
        } else {
          parts.lines.add((k == 'parts' ? 'قطعة' : 'مرفق', _ar(s)));
        }
      }
    }

    final sections = <_Section>[];
    for (final s in [info, work, parts, stop, approval]) {
      if (s.lines.isNotEmpty) sections.add(s);
    }
    if (heading.isEmpty) heading = fallbackTitle;
    return _ReportDoc(heading, subtitle, sections);
  }

  static List<(String, String)> _parseFields(dynamic raw) {
    var v = raw;
    if (v is String) {
      final t = v.trim();
      if (t.isEmpty) return const [];
      try {
        v = jsonDecode(t);
      } catch (_) {
        return [(('تفاصيل'), t)];
      }
    }
    final out = <(String, String)>[];
    if (v is List) {
      for (final it in v) {
        if (it is Map) {
          final label = (it['label'] ?? it['name'] ?? it['key'] ?? '').toString();
          final value = (it['value'] ?? it['val'] ?? '').toString();
          if (label.isEmpty) continue;
          out.add((label, _ar(value)));
        } else if (it != null) {
          out.add(('تفاصيل', _ar(it.toString())));
        }
      }
    } else if (v is Map) {
      v.forEach((k, val) {
        if (val == null) return;
        final s = val.toString().trim();
        if (s.isEmpty) return;
        out.add((_labels[k.toString()] ?? _humanKey(k.toString()), _ar(s)));
      });
    }
    return out;
  }

  static String _value(String key, dynamic v) {
    final s = v.toString().trim();
    if (s.isEmpty) return '';
    if (key.endsWith('_at') || key.endsWith('_date') || key == 'created_at' || key == 'done_date') {
      return _date(v);
    }
    if (v is num) {
      if (key == 'downtime_hours') return '${v == v.roundToDouble() ? v.toInt() : v} ساعة';
      return v == v.roundToDouble() ? '${v.toInt()}' : '$v';
    }
    return _ar(s);
  }

  /// ترجمة القيم التقنية لعربي مفهوم (صيانة/معتمد/وردية صباحية…).
  static String _ar(dynamic v) {
    if (v == null) return '';
    final s = v.toString().trim();
    if (s.isEmpty) return '';
    final direct = _valueAr[s.toLowerCase()];
    if (direct != null) return direct;
    // قيم مركّبة زي "maintenance · morning"
    if (s.contains(' · ')) {
      return s.split(' · ').map((e) => _ar(e)).join(' · ');
    }
    if (s.contains(',')) {
      return s.split(',').map((e) => _ar(e)).join('، ');
    }
    return s;
  }

  /// تحويل مفتاح تقني لعنوان عربي مقروء.
  static String _humanKey(String key) {
    const map = {
      'ne': 'النمرة',
      'cv': 'معامل الاختلاف',
      'tpi': 'البرمات/بوصة',
      'tpm': 'البرمات/متر',
      'csp': 'قوة الشلة',
      'moisture': 'الرطوبة',
      'temp': 'الحرارة',
      'rh': 'الرطوبة النسبية',
    };
    return map[key.toLowerCase()] ?? key.replaceAll('_', ' ');
  }

  /// التواريخ بصيغة مقروءة (يوم/شهر/سنة + ساعة) بدل ISO.
  static String _date(dynamic v) {
    if (v == null) return '';
    final raw = v.toString().trim();
    if (raw.isEmpty) return '';
    final t = parseServerTime(raw);
    if (t == null) return raw;
    final hasTime = raw.contains('T') || raw.contains(':');
    if (!hasTime) return fmtDate(t);
    final hour24 = t.hour;
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    final minute = t.minute.toString().padLeft(2, '0');
    final suffix = hour24 < 12 ? 'ص' : 'م';
    return '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}/${t.year} — $hour12:$minute $suffix';
  }

}
