import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/export_service.dart';
import '../../core/session.dart';
import 'report_actions.dart';
import 'report_spec.dart';
import '../../data/models/ops.dart';
import '../../app/ui.dart';

/// التشغيل: تقارير الورديات وملاحظات التشغيل.
class OpsScreen extends ConsumerStatefulWidget {
  const OpsScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  ConsumerState<OpsScreen> createState() => _OpsScreenState();
}

class _OpsScreenState extends ConsumerState<OpsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this, initialIndex: widget.initialTab);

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
            tabs: const [Tab(text: 'تقارير الورديات'), Tab(text: 'ملاحظات التشغيل')],
          ),
        ),
        Expanded(child: TabBarView(controller: _tabs, children: const [_ReportsTab(), _NotesTab()])),
      ],
    );
  }
}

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

// ---------------------------- shift reports ----------------------------

class _ReportsTab extends ConsumerStatefulWidget {
  const _ReportsTab();

  @override
  ConsumerState<_ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends ConsumerState<_ReportsTab> {
  late Future<List<ShiftReport>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<ShiftReport>> _load() async {
    final raw = await ref.read(apiClientProvider).get('/reports');
    return ((raw is Map ? raw['reports'] : raw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ShiftReport.fromJson)
        .toList();
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _newReport() async {
    final me = ref.watch(sessionProvider).value;
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ReportDialog(role: me?.role ?? 'production', isManager: me?.isManager ?? false),
    );
    if (res == null) return;
    try {
      await ref.read(apiClientProvider).post('/reports', body: res);
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتسجل التقرير')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    final isManager = me?.isManager ?? false;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            heroTag: 'reportsPdf',
            backgroundColor: Colors.white,
            foregroundColor: GhazlTheme.navy,
            tooltip: 'تقارير الورديات PDF',
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              try {
                await exportServerPdf(ref.read(apiClientProvider), '/reports/pdf', filename: 'reports');
              } catch (e) {
                messenger.showSnackBar(SnackBar(content: Text('تعذر التصدير: $e')));
              }
            },
            child: const Icon(Icons.picture_as_pdf_outlined),
          ),
          const SizedBox(height: 10),
          FloatingActionButton.extended(
            heroTag: 'newReport',
            onPressed: _newReport,
            backgroundColor: GhazlTheme.navy,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add),
            label: const Text('تقرير'),
          ),
        ],
      ),
      body: FutureBuilder<List<ShiftReport>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) return _errorBox('${snap.error}', _reload);
          final rows = snap.data ?? const <ShiftReport>[];
          if (rows.isEmpty) return const Center(child: Text('مفيش تقارير'));
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final r = rows[i];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text('${r.deptLabel} · ${r.shiftLabel} — ${r.reportDate}',
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: GhazlTheme.navy.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(r.statusLabel, style: const TextStyle(fontSize: 10.5)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            if (r.countNe != null) _kv('عدد', r.countNe!),
                            if (r.kg != null) _kv('كجم', r.kg!),
                            if (r.efficiency != null) _kv('كفاءة', r.efficiency!),
                            if (r.breakage != null) _kv('تالف', r.breakage!),
                            if (r.wasteKg != null) _kv('هالك', r.wasteKg!),
                          ],
                        ),
                        if (r.notes.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(r.notes, style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                        ],
                        const SizedBox(height: 4),
                        Text('بواسطة ${r.createdByName}',
                            style: const TextStyle(fontSize: 10.5, color: GhazlTheme.muted)),
                        const SizedBox(height: 2),
                        ReportActions(
                          row: {
                            'id': r.id,
                            'department': r.deptLabel,
                            'shift': r.shiftLabel,
                            'report_date': r.reportDate,
                            'count_ne': r.countNe,
                            'kg': r.kg,
                            'efficiency': r.efficiency,
                            'breakage': r.breakage,
                            'waste_kg': r.wasteKg,
                            'notes': r.notes,
                            'status': r.statusLabel,
                            'created_by_name': r.createdByName,
                            'reviewed_by_name': r.reviewedByName,
                          },
                          title: 'تقرير وردية ${r.shiftLabel} — ${r.reportDate}',
                          pdfPath: '/reports/pdf',
                          pdfQuery: {'id': r.id},
                        ),
                        if (isManager && r.status == 'submitted')
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: Wrap(
                              spacing: 6,
                              children: [
                                TextButton(
                                  onPressed: () => _review(r, 'approve'),
                                  child: const Text('اعتماد', style: TextStyle(fontSize: 11.5)),
                                ),
                                TextButton(
                                  onPressed: () => _review(r, 'reject'),
                                  child: const Text('رفض',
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
    );
  }

  Widget _kv(String label, double v) => Text('$label: ${v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1)}',
      style: const TextStyle(fontSize: 11.5, color: GhazlTheme.ink));

  Future<void> _review(ShiftReport r, String action) async {
    var note = '';
    if (action == 'reject') {
      final c = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('سبب الرفض'),
          content: TextField(controller: c, maxLines: 2, decoration: const InputDecoration(labelText: 'الملاحظة')),
          actions: [
            TextButton(onPressed: () => closeDialog(_, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => closeDialog(_, true), child: const Text('رفض')),
          ],
        ),
      );
      note = c.text.trim();
      c.dispose();
      if (ok != true || note.isEmpty) return;
    }
    try {
      await ref.read(apiClientProvider).post('/reports/review', body: {
        'id': r.id,
        'decision': action == 'reject' ? 'rejected' : 'approved',
        if (note.isNotEmpty) 'note': note,
      });
      if (!mounted) return;
      _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}

class _ReportDialog extends ConsumerStatefulWidget {
  const _ReportDialog({required this.role, required this.isManager});
  final String role;
  final bool isManager;

  @override
  ConsumerState<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends ConsumerState<_ReportDialog> {
  /// حقول مخصصة (+إضافة حقل) — بتتبعت للسيرفر في fields: [{label, value}].
  final List<MapEntry<TextEditingController, TextEditingController>> _customs = [];
  final Map<String, TextEditingController> _ctl = {};
  final Map<String, String> _picked = {};
  List<String> _machines = const [];
  List<String> _items = const [];
  late String _dept = widget.isManager ? 'production' : widget.role;
  String _shift = 'morning';
  DateTime _date = DateTime.now();
  String? _error;

  List<ReportFieldSpec> get _specs => reportFieldsByDept[_dept] ?? reportFieldsByDept['manager']!;

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  /// قوايم الماكينات والأصناف للفورم (لو فشلت، الحقل يبقى نص حر).
  Future<void> _loadOptions() async {
    try {
      final raw = await ref.read(apiClientProvider).get('/machines');
      final list = (raw is Map ? (raw['machines'] ?? raw['rows'] ?? raw['items']) : raw) as List? ?? const [];
      final names = <String>[];
      for (final m in list.whereType<Map>()) {
        final name = (m['name'] ?? m['machine_name'] ?? m['no'] ?? m['code'] ?? '').toString().trim();
        if (name.isNotEmpty) names.add(name);
      }
      if (mounted) setState(() => _machines = names);
    } catch (_) {}
    try {
      final raw = await ref.read(apiClientProvider).get('/items');
      final list = (raw is Map ? (raw['items'] ?? raw['rows']) : raw) as List? ?? const [];
      final names = <String>[];
      for (final m in list.whereType<Map>()) {
        final name = (m['name'] ?? '').toString().trim();
        if (name.isNotEmpty) names.add(name);
      }
      if (mounted) setState(() => _items = names);
    } catch (_) {}
  }

  TextEditingController _c(String key) => _ctl.putIfAbsent(key, TextEditingController.new);

  List<String> _optionsFor(ReportFieldSpec f) {
    if (f.optionsFrom == 'machines') return _machines;
    if (f.optionsFrom == 'items') return _items;
    if (f.key == 'move') return const ['استلام', 'صرف'];
    if (f.key == 'work_type') return const ['صيانة وقائية', 'إصلاح', 'طارئ'];
    if (f.key == 'importance') return const ['عادي', 'مهم', 'عاجل'];
    return const [];
  }

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    for (final e in _customs) {
      e.key.dispose();
      e.value.dispose();
    }
    super.dispose();
  }

  String get _dateStr =>
      '${_date.year.toString().padLeft(4, '0')}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}';

  String _valueOf(ReportFieldSpec f) {
    final opts = _optionsFor(f);
    if (opts.isNotEmpty) return (_picked[f.key] ?? '').trim();
    return _c(f.key).text.trim();
  }

  void _save() {
    // الإجباري بيتفحص هنا برسالة عربية واضحة (والسيرفر بيفرضه كمان).
    for (final f in _specs) {
      if (f.required && _valueOf(f).isEmpty) {
        setState(() => _error = 'لازم تكتب: ${f.label}');
        return;
      }
    }
    final body = <String, dynamic>{
      'department': _dept,
      'shift': _shift,
      'report_date': _dateStr,
      'submit': true,
    };
    final fields = <Map<String, String>>[];
    for (final f in _specs) {
      final v = _valueOf(f);
      if (v.isEmpty) continue;
      if (f.serverKey != null) {
        body[f.serverKey!] = v;
      } else {
        fields.add({'label': f.label, 'value': v});
      }
    }
    final notes = _c('notes').text.trim();
    if (notes.isNotEmpty) body['notes'] = notes;
    for (final e in _customs) {
      if (e.key.text.trim().isNotEmpty && e.value.text.trim().isNotEmpty) {
        fields.add({'label': e.key.text.trim(), 'value': e.value.text.trim()});
      }
    }
    body['fields'] = fields;
    closeDialog(context, body);
  }

  @override
  Widget build(BuildContext context) {
    final depts = widget.isManager ? deptAr.keys.toList() : [widget.role];
    return AlertDialog(
      title: const Text('تقرير وردية'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButton<String>(
              value: depts.contains(_dept) ? _dept : depts.first,
              isExpanded: true,
              items: [for (final d in depts) DropdownMenuItem(value: d, child: Text(deptAr[d] ?? d))],
              onChanged: widget.isManager
                  ? (v) => setState(() {
                        _dept = v ?? _dept;
                        _error = null;
                      })
                  : null,
            ),
            const SizedBox(height: 8),
            DropdownButton<String>(
              value: _shift,
              isExpanded: true,
              items: [for (final s in shiftAr.keys) DropdownMenuItem(value: s, child: Text(shiftAr[s] ?? s))],
              onChanged: (v) => setState(() => _shift = v ?? 'morning'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('التاريخ: ', style: TextStyle(fontSize: 12)),
                TextButton(
                  onPressed: () async {
                    final p = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime.now().subtract(const Duration(days: 30)),
                      lastDate: DateTime.now(),
                    );
                    if (p != null) setState(() => _date = p);
                  },
                  child: Text(_dateStr),
                ),
              ],
            ),
            for (final f in _specs) ...[
              if (_optionsFor(f).isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: _picked[f.key],
                  isExpanded: true,
                  decoration: InputDecoration(labelText: f.required ? '${f.label} *' : f.label),
                  items: [for (final o in _optionsFor(f)) DropdownMenuItem(value: o, child: Text(o))],
                  onChanged: (v) => setState(() => _picked[f.key] = v ?? ''),
                )
              else
                TextField(
                  controller: _c(f.key),
                  keyboardType: f.numeric ? TextInputType.number : TextInputType.text,
                  maxLines: f.key == 'details' ? 3 : 1,
                  decoration: InputDecoration(labelText: f.required ? '${f.label} *' : f.label),
                ),
              const SizedBox(height: 8),
            ],
            TextField(controller: _c('notes'), maxLines: 2, decoration: const InputDecoration(labelText: 'ملاحظات')),
            const SizedBox(height: 6),
            for (var i = 0; i < _customs.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _customs[i].key,
                        decoration: const InputDecoration(labelText: 'اسم الحقل'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        controller: _customs[i].value,
                        decoration: const InputDecoration(labelText: 'القيمة'),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => setState(() {
                        final e = _customs.removeAt(i);
                        e.key.dispose();
                        e.value.dispose();
                      }),
                    ),
                  ],
                ),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => setState(() =>
                    _customs.add(MapEntry(TextEditingController(), TextEditingController()))),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('إضافة حقل', style: TextStyle(fontSize: 12.5)),
              ),
            ),
            if (_error != null) Text(_error!, style: const TextStyle(color: GhazlTheme.danger, fontSize: 12)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => closeDialog(context), child: const Text('إلغاء')),
        FilledButton(onPressed: _save, child: const Text('إرسال')),
      ],
    );
  }
}

class _NotesTab extends ConsumerStatefulWidget {
  const _NotesTab();

  @override
  ConsumerState<_NotesTab> createState() => _NotesTabState();
}

class _NotesTabState extends ConsumerState<_NotesTab> {
  late Future<List<OpsNote>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<OpsNote>> _load() async {
    final raw = await ref.read(apiClientProvider).get('/ops-notes');
    return ((raw is Map ? raw['notes'] : raw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(OpsNote.fromJson)
        .toList();
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _addNote() async {
    final me = ref.watch(sessionProvider).value;
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _NoteDialog(role: me?.role ?? 'production', isManager: me?.isManager ?? false),
    );
    if (res == null) return;
    try {
      await ref.read(apiClientProvider).post('/ops-notes', body: res);
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتسجلت الملاحظة')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addNote,
        backgroundColor: GhazlTheme.navy,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('ملاحظة'),
      ),
      body: FutureBuilder<List<OpsNote>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) return _errorBox('${snap.error}', _reload);
          final rows = snap.data ?? const <OpsNote>[];
          if (rows.isEmpty) return const Center(child: Text('مفيش ملاحظات'));
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final n = rows[i];
                final tone = n.level == 'urgent'
                    ? GhazlTheme.danger
                    : (n.level == 'important' ? Colors.orange.shade800 : GhazlTheme.navy);
                return Card(
                  child: ListTile(
                    leading: Icon(Icons.sticky_note_2_outlined, color: tone),
                    title: Text(n.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      '${n.deptLabel} · ${n.noteDate} · ${n.levelLabel}${n.body.isNotEmpty ? '\n${n.body}' : ''}',
                      style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted),
                    ),
                    isThreeLine: n.body.isNotEmpty,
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

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.role, required this.isManager});
  final String role;
  final bool isManager;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  late String _dept = widget.isManager ? 'production' : widget.role;
  String _level = 'normal';
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _save() {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = 'اكتب عنوان الملاحظة');
      return;
    }
    final now = DateTime.now();
    final day =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    closeDialog(context, {
      'department': _dept,
      'note_date': day,
      'level': _level,
      'title': _title.text.trim(),
      'body': _body.text.trim(),
      'submit': true,
    });
  }

  @override
  Widget build(BuildContext context) {
    final depts = widget.isManager ? deptAr.keys.toList() : [widget.role];
    return AlertDialog(
      title: const Text('ملاحظة تشغيل'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButton<String>(
              value: depts.contains(_dept) ? _dept : depts.first,
              isExpanded: true,
              items: [for (final d in depts) DropdownMenuItem(value: d, child: Text(deptAr[d] ?? d))],
              onChanged: widget.isManager ? (v) => setState(() => _dept = v ?? _dept) : null,
            ),
            const SizedBox(height: 8),
            DropdownButton<String>(
              value: _level,
              isExpanded: true,
              items: const [
                DropdownMenuItem(value: 'normal', child: Text('عادي')),
                DropdownMenuItem(value: 'important', child: Text('مهم')),
                DropdownMenuItem(value: 'urgent', child: Text('عاجل')),
              ],
              onChanged: (v) => setState(() => _level = v ?? 'normal'),
            ),
            const SizedBox(height: 8),
            TextField(controller: _title, decoration: const InputDecoration(labelText: 'العنوان')),
            const SizedBox(height: 8),
            TextField(controller: _body, maxLines: 3, decoration: const InputDecoration(labelText: 'التفاصيل')),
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
