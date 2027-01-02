import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';
import 'review_screen.dart';

/// تقارير الحالات الاستثنائية (ملاحظات الفني): الفني يكتب حالة صادفها على ماكينة،
/// مسئول الجودة يعتمدها أولًا، ثم المدير يعتمدها نهائيًا. نفس مسار الموقع القديم.
class ExceptionsScreen extends ConsumerStatefulWidget {
  const ExceptionsScreen({super.key});

  @override
  ConsumerState<ExceptionsScreen> createState() => _ExceptionsScreenState();
}

const _machineTypes = {
  'carding': 'كرد',
  'drawing': 'سحب',
  'roving': 'مبروم',
  'spinning': 'غزل',
  'twisting': 'برم',
  'winding': 'تدوير',
  'general': 'عام',
};

const _problemTypes = {
  'mechanical': 'ميكانيكي',
  'electrical': 'كهربائي',
  'yarn_quality': 'جودة الخيط',
  'raw_material': 'خامة',
  'safety': 'سلامة',
  'other': 'أخرى',
};

const _statusAr = {
  'submitted': 'بانتظار المراجعة',
  'quality_approved': 'معتمد من الجودة',
  'approved': 'معتمد نهائيًا',
  'rejected': 'مرفوض',
};

class _ExceptionsScreenState extends ConsumerState<ExceptionsScreen> {
  late Future<List<dynamic>> _f = _load();
  String _filter = '';

  ApiClient get _api => ref.read(apiClientProvider);

  Future<List<dynamic>> _load() async {
    final raw = await _api.get('/exceptions');
    return raw is List ? raw : const [];
  }

  void _reload() => setState(() => _f = _load());

  Future<void> _form(Map<String, dynamic>? row) async {
    final machineNo = TextEditingController(text: (row?['machine_no'] ?? '').toString());
    final location = TextEditingController(text: (row?['location'] ?? '').toString());
    final desc = TextEditingController(text: (row?['description'] ?? '').toString());
    final action = TextEditingController(text: (row?['action_taken'] ?? '').toString());
    String mtype = (row?['machine_type'] ?? 'spinning').toString();
    String ptype = (row?['problem_type'] ?? 'mechanical').toString();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(row == null ? 'تقرير حالة استثنائية' : 'تعديل التقرير'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: mtype,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'نوع الماكينة'),
                  items: [
                    for (final e in _machineTypes.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value, style: const TextStyle(fontSize: 13))),
                  ],
                  onChanged: (v) => setSt(() => mtype = v ?? mtype),
                ),
                TextField(controller: machineNo, decoration: const InputDecoration(labelText: 'رقم الماكينة')),
                DropdownButtonFormField<String>(
                  value: ptype,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'نوع المشكلة'),
                  items: [
                    for (final e in _problemTypes.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value, style: const TextStyle(fontSize: 13))),
                  ],
                  onChanged: (v) => setSt(() => ptype = v ?? ptype),
                ),
                TextField(controller: location, decoration: const InputDecoration(labelText: 'المكان (اختياري)')),
                TextField(
                  controller: desc,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'وصف الحالة'),
                ),
                TextField(
                  controller: action,
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'الإجراء اللي اتعمل (اختياري)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (machineNo.text.trim().isEmpty || desc.text.trim().isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('رقم الماكينة والوصف مطلوبين')),
        );
      }
      return;
    }
    final body = {
      'machine_type': mtype,
      'machine_no': machineNo.text.trim(),
      'problem_type': ptype,
      'location': location.text.trim(),
      'description': desc.text.trim(),
      'action_taken': action.text.trim(),
    };
    try {
      if (row == null) {
        await _api.post('/exceptions', body: body);
        // مش بنفترض إنها اتحفظت — بنقراها تاني ونتأكد إنها بانتظار اعتماد المدير.
        final msg = await _verifyCreated(body);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(msg),
          duration: const Duration(seconds: 6),
          backgroundColor: msg.startsWith('اتحفظت ووصلت') ? GhazlTheme.navy : GhazlTheme.danger,
        ));
      } else {
        await _api.post('/exceptions/update', body: {...body, 'id': row['id']});
      }
      _reload();
      // عدّاد «مستني اعتمادك» عند المدير يتحدّث فورًا.
      ref.invalidate(pendingReviewsProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذّر الحفظ: $e')));
      }
    }
  }

  /// دور الحسابات مش مسموح له ينشئ حالة (السيرفر بيرفض بـ403) — الزرار يختفي.
  bool get _canCreate => ref.read(sessionProvider).value?.role != 'accounts';

  /// بيتأكد من السيرفر إن الحالة الجديدة اتحفظت وحالتها «بانتظار المراجعة».
  Future<String> _verifyCreated(Map<String, dynamic> body) async {
    try {
      final raw = await _api.get('/exceptions');
      final list = ((raw is Map ? (raw['exceptions'] ?? raw['items']) : raw) as List? ?? const [])
          .whereType<Map>()
          .toList();
      if (list.isEmpty) return 'السيرفر رجّع قايمة حالات فاضية بعد الحفظ — راجع مع السيرفر';
      // أحدث حالة: بنطابق الوصف/رقم الماكينة، وإلا بناخد الأحدث.
      Map? hit;
      for (final r in list.reversed) {
        if ((r['description'] ?? '').toString().trim() == body['description'] &&
            (r['machine_no'] ?? '').toString().trim() == body['machine_no']) {
          hit = r;
          break;
        }
      }
      hit ??= list.first;
      final st = (hit['status'] ?? '').toString();
      if (st == 'submitted') return 'اتحفظت وبانتظار المراجعة (الجودة ثم المدير)';
      if (st == 'quality_approved') return 'اتحفظت — معتمدة من الجودة وبانتظار اعتماد المدير';
      if (st == 'approved') return 'اتحفظت ومعتمدة نهائيًا';
      if (st == 'rejected') return 'اتحفظت لكنها مرفوضة — راجع سبب الرفض';
      if (st.isEmpty) return 'اتحفظت بس السيرفر مش راجع حالة السجل — قول للمدير يراجعها';
      return 'اتحفظت لكن حالتها «${_statusAr[st] ?? st}» مش «بانتظار المراجعة» — مش هتظهر في اعتمادات المدير';
    } catch (e) {
      return 'اتحفظت بس التأكد من السيرفر فشل: $e';
    }
  }

  Future<void> _review(Map<String, dynamic> row, String decision) async {
    String note = '';
    if (decision == 'reject') {
      final c = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('سبب الرفض'),
          content: TextField(controller: c, decoration: const InputDecoration(labelText: 'ملاحظة للفني (مطلوبة)')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد الرفض')),
          ],
        ),
      );
      if (ok != true) return;
      note = c.text.trim();
      if (note.isEmpty) return;
    }
    try {
      await _api.post('/exceptions/review', body: {'id': row['id'], 'decision': decision, 'note': note});
      _reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذّر الاعتماد: $e')));
      }
    }
  }

  /// PDF عربي مولّد على السيرفر (نفس مولّد الموقع) وبعدين بيتشارك/يتفتح.
  Future<void> _pdf() async {
    try {
      final bytes = await _api.getBytes('/exceptions/pdf', query: {
        if (_filter.isNotEmpty) 'status': _filter,
      });
      if (bytes.isEmpty) return;
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/exceptions-${DateTime.now().millisecondsSinceEpoch}.pdf');
      await f.writeAsBytes(bytes);
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], text: 'الحالات الاستثنائية'));
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر التصدير: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    final canReview = me != null && (me.role == 'quality' || me.isManager);
    return Scaffold(
      appBar: AppBar(
        title: const Text('الحالات الاستثنائية'),
        actions: [
          IconButton(
            tooltip: 'تنزيل PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: _pdf,
          ),
        ],
      ),
      backgroundColor: GhazlTheme.bg,
      floatingActionButton: !_canCreate
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _form(null),
              icon: const Icon(Icons.add),
              label: const Text('إضافة حالة جديدة'),
            ),
      body: FutureBuilder<List<dynamic>>(
        future: _f,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('${snap.error}', style: const TextStyle(color: GhazlTheme.danger)));
          }
          final all = snap.data ?? const [];
          final rows = all.where((r) => _filter.isEmpty || (r['status'] ?? '') == _filter).toList();
          return Column(
            children: [
              if (_canCreate)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => _form(null),
                    icon: const Icon(Icons.add_circle_outline, size: 19),
                    label: const Text('إضافة حالة جديدة', style: TextStyle(fontWeight: FontWeight.w700)),
                    style: FilledButton.styleFrom(
                      backgroundColor: GhazlTheme.navy,
                      minimumSize: const Size.fromHeight(46),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 46,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  children: [
                    for (final e in [const MapEntry('', 'كل الحالات'), ..._statusAr.entries.map((x) => MapEntry(x.key, x.value))])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ChoiceChip(
                          selected: _filter == e.key,
                          label: Text(e.value, style: const TextStyle(fontSize: 12)),
                          onSelected: (_) => setState(() => _filter = e.key),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: rows.isEmpty
                    ? const Center(child: Text('لا تقارير في هذه الحالة', style: TextStyle(fontSize: 13)))
                    : ListView(
                        padding: const EdgeInsets.all(12),
                        children: [
                          for (final r in rows)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: GhazlCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${_machineTypes[(r['machine_type'] ?? '').toString()] ?? ''} — ماكينة ${r['machine_no'] ?? ''}',
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: switch ((r['status'] ?? '').toString()) {
                                              'approved' => Colors.green.withValues(alpha: 0.14),
                                              'quality_approved' => Colors.blue.withValues(alpha: 0.12),
                                              'rejected' => Colors.red.withValues(alpha: 0.12),
                                              _ => Colors.orange.withValues(alpha: 0.15),
                                            },
                                            borderRadius: BorderRadius.circular(20),
                                          ),
                                          child: Text(
                                            _statusAr[(r['status'] ?? '').toString()] ?? '',
                                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${_problemTypes[(r['problem_type'] ?? '').toString()] ?? ''} · '
                                      '${(r['created_at'] ?? '').toString().split('T').first} · ${r['created_by'] ?? ''}',
                                      style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted),
                                    ),
                                    const SizedBox(height: 6),
                                    Text((r['description'] ?? '').toString(),
                                        style: const TextStyle(fontSize: 12, height: 1.5)),
                                    if ((r['action_taken'] ?? '').toString().isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text('الإجراء: ${r['action_taken']}',
                                            style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                                      ),
                                    if (canReview && (r['status'] ?? '') != 'approved' && (r['status'] ?? '') != 'rejected')
                                      Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: Row(
                                          children: [
                                            FilledButton(
                                              onPressed: () => _review(r, 'approve'),
                                              child: Text((r['status'] ?? '') == 'submitted' && me?.role == 'quality'
                                                  ? 'اعتماد الجودة'
                                                  : 'اعتماد'),
                                            ),
                                            const SizedBox(width: 8),
                                            OutlinedButton(
                                              onPressed: () => _review(r, 'reject'),
                                              child: const Text('رفض'),
                                            ),
                                            const Spacer(),
                                            if ((r['status'] ?? '') == 'submitted')
                                              TextButton(
                                                onPressed: () => _form(r.cast<String, dynamic>()),
                                                child: const Text('تعديل'),
                                              ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
