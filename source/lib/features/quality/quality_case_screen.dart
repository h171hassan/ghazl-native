import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';

const caseStatusAr = <String, String>{
  'open': 'مفتوحة',
  'in_progress': 'جاري العمل',
  'closed': 'مغلقة',
};

/// حالة جودة: تفاصيل الحالة وإجراء تصحيحي وتغيير الحالة.
class QualityCaseScreen extends ConsumerStatefulWidget {
  const QualityCaseScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<QualityCaseScreen> createState() => _QualityCaseScreenState();
}

class _QualityCaseScreenState extends ConsumerState<QualityCaseScreen> {
  late Future<Map<String, dynamic>?> _future;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Map<String, dynamic>?> _load() async {
    final raw = await ref.read(apiClientProvider).get('/records');
    final list = (raw as List? ?? const []).whereType<Map<String, dynamic>>().toList();
    for (final r in list) {
      if ((r['id'] ?? '').toString() == widget.id) return r;
    }
    return null;
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _changeStatus(Map<String, dynamic> r, String next) async {
    final ca = TextEditingController(text: (r['corrective_action'] ?? '').toString());
    final asg = TextEditingController(text: (r['assignee'] ?? '').toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('تغيير الحالة إلى «${caseStatusAr[next] ?? next}»'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: ca, maxLines: 2, decoration: const InputDecoration(labelText: 'الإجراء التصحيحي')),
              const SizedBox(height: 8),
              TextField(controller: asg, decoration: const InputDecoration(labelText: 'المسؤول (اختياري)')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).post('/records/status', body: {
        'id': widget.id,
        'status': next,
        if (ca.text.trim().isNotEmpty) 'corrective_action': ca.text.trim(),
        if (asg.text.trim().isNotEmpty) 'assignee': asg.text.trim(),
      });
      _reload();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message), backgroundColor: GhazlTheme.danger));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    final canManage = me?.role == 'manager' || me?.role == 'quality';
    return Scaffold(
      backgroundColor: GhazlTheme.bg,
      appBar: AppBar(
        title: const Text('حالة جودة'),
        actions: [IconButton(onPressed: _busy ? null : _reload, icon: const Icon(Icons.refresh))],
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('${snap.error}', style: const TextStyle(color: GhazlTheme.danger)));
          }
          final r = snap.data;
          if (r == null) return const Center(child: Text('الحالة مش موجودة'));
          final status = (r['status'] ?? 'open').toString();
          Map<String, dynamic> payload = const {};
          try {
            final p = r['payload'];
            if (p is String && p.isNotEmpty) payload = (jsonDecode(p) as Map).cast<String, dynamic>();
          } catch (_) {}
          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: status == 'closed'
                                  ? Colors.green.withValues(alpha: 0.14)
                                  : (status == 'in_progress' ? Colors.orange.withValues(alpha: 0.16) : GhazlTheme.danger.withValues(alpha: 0.12)),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              caseStatusAr[status] ?? status,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const Spacer(),
                          if ((r['recurrence'] ?? 0) is num && (r['recurrence'] as num) > 0)
                            Text('تكرر ${r['recurrence']} مرة', style: const TextStyle(fontSize: 10.5, color: GhazlTheme.muted)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text((r['summary'] ?? '').toString(), style: const TextStyle(fontSize: 13.5, height: 1.5, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 10),
                      _line('المرحلة', r['stage']),
                      if ((r['machine'] ?? '').toString().isNotEmpty) _line('الماكينة', r['machine']),
                      if ((r['lot_no'] ?? '').toString().isNotEmpty) _line('اللوت', r['lot_no']),
                      if ((r['created_by_name'] ?? '').toString().isNotEmpty) _line('فتحها', r['created_by_name']),
                      _line('التاريخ', (r['created_at'] ?? '').toString().replaceAll('T', ' ').split('.').first),
                      if ((r['defect_key'] ?? '').toString().isNotEmpty) _line('سبب محتمل', r['defect_key']),
                      if ((r['corrective_action'] ?? '').toString().isNotEmpty) _line('الإجراء التصحيحي', r['corrective_action']),
                      if ((r['assignee_name'] ?? r['assignee'] ?? '').toString().isNotEmpty) _line('المسؤول', r['assignee_name'] ?? r['assignee']),
                    ],
                  ),
                ),
              ),
              if (payload.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text('بيانات الحالة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final e in payload.entries)
                          if (e.value != null && e.value.toString().isNotEmpty) _line(e.key.toString(), e.value),
                      ],
                    ),
                  ),
                ),
              ],
              if (canManage) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (status != 'in_progress')
                      OutlinedButton(
                        onPressed: _busy ? null : () => _changeStatus(r, 'in_progress'),
                        child: const Text('جاري العمل'),
                      ),
                    const SizedBox(width: 8),
                    if (status != 'closed')
                      FilledButton(
                        onPressed: _busy ? null : () => _changeStatus(r, 'closed'),
                        child: const Text('إغلاق'),
                      ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _line(String label, dynamic value) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: RichText(
          text: TextSpan(
            style: const TextStyle(fontSize: 12, color: GhazlTheme.ink, height: 1.4),
            children: [
              TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w800)),
              TextSpan(text: (value ?? '').toString()),
            ],
          ),
        ),
      );
}
