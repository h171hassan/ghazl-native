import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import 'report_actions.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';

const levelAr = <String, String>{'normal': 'عادي', 'important': 'مهم', 'urgent': 'عاجل'};
const statusAr = <String, String>{
  'draft': 'مسودة',
  'submitted': 'مستني اعتماد',
  'approved': 'معتمد',
  'rejected': 'مرفوض',
};

/// ملاحظات التشغيل: كروت بحالة ملوّنة، اعتماد/رفض للمدير، وقسم «اتعمدت اليوم».
class OpsNotesScreen extends ConsumerStatefulWidget {
  const OpsNotesScreen({super.key});

  @override
  ConsumerState<OpsNotesScreen> createState() => _OpsNotesScreenState();
}

class _OpsNotesScreenState extends ConsumerState<OpsNotesScreen> {
  late Future<List<Map<String, dynamic>>> _future;
  int _tab = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final raw = await ref.read(apiClientProvider).get('/ops-notes');
    return ((raw is Map ? raw['notes'] : raw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  void _reload() => setState(() => _future = _load());

  void _snack(String t, {bool bad = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t), backgroundColor: bad ? GhazlTheme.danger : GhazlTheme.navy),
    );
  }

  Future<void> _review(Map<String, dynamic> n, String decision) async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(decision == 'approved' ? 'اعتماد الملاحظة' : 'رفض الملاحظة'),
        content: TextField(
          controller: note,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: decision == 'approved' ? 'ملاحظة (اختياري)' : 'سبب الرفض (مطلوب)',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('تأكيد')),
        ],
      ),
    );
    if (ok != true) return;
    if (decision == 'rejected' && note.text.trim().isEmpty) {
      _snack('الرفض محتاج سبب', bad: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).post('/ops-notes/review', body: {
        'id': n['id'],
        'decision': decision,
        if (note.text.trim().isNotEmpty) 'note': note.text.trim(),
      });
      _snack(decision == 'approved' ? 'تم الاعتماد' : 'تم الرفض');
      _reload();
    } on ApiException catch (e) {
      _snack(e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Color _levelColor(String lvl) => switch (lvl) {
        'urgent' => const Color(0xFFB42318),
        'important' => const Color(0xFFB45309),
        _ => GhazlTheme.navy,
      };

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    final canReview = me?.role == 'manager';
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('ملاحظات التشغيل'),
        actions: [IconButton(onPressed: _busy ? null : _reload, icon: const Icon(Icons.refresh))],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('${snap.error}', style: const TextStyle(color: GhazlTheme.danger)));
          }
          final all = snap.data ?? const <Map<String, dynamic>>[];
          final pending = all.where((n) => (n['status'] ?? '') == 'submitted').toList();
          final approved = all.where((n) => (n['status'] ?? '') == 'approved').toList();
          final list = _tab == 0 ? all : pending;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: Row(
                  children: [
                    Text(
                      '${pending.length} مستنية اعتمادك',
                      style: TextStyle(fontSize: 12, color: Theme.of(context).textTheme.bodySmall?.color),
                    ),
                    const Spacer(),
                    SegmentedButton<int>(
                      segments: [
                        ButtonSegment(value: 0, label: Text('الكل (${all.length})')),
                        ButtonSegment(value: 1, label: Text('لل اعتماد (${pending.length})')),
                      ],
                      selected: {_tab},
                      onSelectionChanged: (s) => setState(() => _tab = s.first),
                      style: ButtonStyle(
                        textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: list.isEmpty
                      ? const Center(child: Text('مفيش ملاحظات'))
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: list.length + (approved.isEmpty || _tab == 1 ? 0 : 1),
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            if (i == list.length) {
                              return Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: GhazlCard(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text('اتعمدت اليوم (${approved.length})',
                                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      for (final a in approved.take(5))
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 6),
                                          child: Row(
                                            children: [
                                              const Icon(Icons.check_circle, size: 16, color: Color(0xFF15803D)),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text((a['title'] ?? '').toString(),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(fontSize: 12)),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            }
                            final n = list[i];
                            final lvl = (n['level'] ?? 'normal').toString();
                            final st = (n['status'] ?? 'draft').toString();
                            final color = _levelColor(lvl);
                            return GhazlCard(
                              padding: const EdgeInsets.all(13),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      if (st == 'submitted')
                                        StatusPill('مستني اعتماد', color: const Color(0xFFB45309), filled: true),
                                      const Spacer(),
                                      StatusPill(levelAr[lvl] ?? lvl, color: color),
                                      const SizedBox(width: 6),
                                      StatusPill((n['department'] ?? '').toString(), color: GhazlTheme.navy),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text((n['title'] ?? '').toString(),
                                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                                  if ((n['body'] ?? '').toString().isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text((n['body'] ?? '').toString(),
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: 12,
                                            height: 1.45,
                                            color: Theme.of(context).textTheme.bodySmall?.color)),
                                  ],
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Text(
                                        '${n['created_by_name'] ?? n['created_by'] ?? ''} · ${(n['note_date'] ?? n['created_at'] ?? '').toString().split('T').first}',
                                        style: TextStyle(fontSize: 10.5, color: Theme.of(context).textTheme.bodySmall?.color),
                                      ),
                                      const Spacer(),
                                      if (st == 'approved') const StatusPill('معتمد', color: Color(0xFF15803D)),
                                      if (st == 'rejected') const StatusPill('مرفوض', color: GhazlTheme.danger),
                                    ],
                                  ),
                                  ReportActions(
                                    row: n,
                                    title: (n['title'] ?? 'تقرير وردية').toString(),
                                    pdfPath: '/ops-notes/${n['id']}/pdf',
                                  ),
                                  if (canReview && st == 'submitted') ...[
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton(
                                            onPressed: _busy ? null : () => _review(n, 'rejected'),
                                            child: const Text('رفض'),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: FilledButton(
                                            onPressed: _busy ? null : () => _review(n, 'approved'),
                                            child: const Text('اعتماد'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
