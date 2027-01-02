import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/api_client.dart';
import '../../core/export_service.dart';
import '../../core/session.dart';
import '../ops/report_actions.dart';

/// معمل الجودة: ملخص كل اختبار (عدد، متوسط، عدد الراسب) + سجل الفحوص.
class QualityLabScreen extends ConsumerStatefulWidget {
  const QualityLabScreen({super.key});

  @override
  ConsumerState<QualityLabScreen> createState() => _QualityLabScreenState();
}

class _QualityLabScreenState extends ConsumerState<QualityLabScreen> {
  late Future<Map<String, dynamic>> _future;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final raw = await ref.read(apiClientProvider).get('/qchk');
    final m = raw is Map ? raw : <String, dynamic>{};
    return {
      'rows': ((m['rows'] as List?) ?? const []).whereType<Map<String, dynamic>>().toList(),
      'summary': ((m['summary'] as List?) ?? const []).whereType<Map<String, dynamic>>().toList(),
      'can_delete': m['can_delete'] == true,
    };
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _delete(String id) async {
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).post('/qchk/delete', body: {'id': id});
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
    return Scaffold(
      backgroundColor: GhazlTheme.bg,
      appBar: AppBar(
        title: const Text('معمل الجودة'),
        actions: [
          IconButton(
            tooltip: 'تنزيل PDF',
            onPressed: _busy
                ? null
                : () async {
                    final messenger = ScaffoldMessenger.of(context);
                    setState(() => _busy = true);
                    try {
                      await exportServerPdf(ref.read(apiClientProvider), '/qchk/pdf', filename: 'quality-lab');
                    } on ApiException catch (e) {
                      messenger.showSnackBar(SnackBar(content: Text(e.message)));
                    } catch (e) {
                      messenger.showSnackBar(SnackBar(content: Text('تعذر تنزيل الـPDF: $e')));
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            icon: const Icon(Icons.picture_as_pdf_outlined),
          ),
          IconButton(onPressed: _busy ? null : _reload, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('${snap.error}', textAlign: TextAlign.center, style: const TextStyle(color: GhazlTheme.danger)),
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: _reload, child: const Text('جرّب تاني')),
                ]),
              ),
            );
          }
          final d = snap.data ?? const <String, dynamic>{};
          final summary = (d['summary'] as List? ?? const []).cast<Map<String, dynamic>>();
          final rows = (d['rows'] as List? ?? const []).cast<Map<String, dynamic>>();
          final canDelete = d['can_delete'] == true;
          if (rows.isEmpty) {
            return const Center(child: Text('مفيش فحوص مسجلة في آخر ٣٠ يوم'));
          }
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                if (summary.isNotEmpty) ...[
                  const Text('ملخص الاختبارات', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Card(
                    child: Column(
                      children: [
                        for (final s in summary)
                          ListTile(
                            dense: true,
                            title: Text((s['test'] ?? '').toString(), style: const TextStyle(fontSize: 12.5)),
                            subtitle: Text(
                              'عدد ${s['n']} · متوسط ${s['avg']} · راسب ${s['fail']}',
                              style: const TextStyle(fontSize: 11, color: GhazlTheme.muted),
                            ),
                            trailing: (s['fail'] as num? ?? 0) > 0
                                ? Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: GhazlTheme.danger.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '${s['fail']} راسب',
                                      style: const TextStyle(fontSize: 10.5, color: GhazlTheme.danger, fontWeight: FontWeight.w700),
                                    ),
                                  )
                                : const Icon(Icons.check_circle, size: 16, color: Colors.green),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text('سجل الفحوص', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                ],
                for (final r in rows)
                  Card(
                    child: ListTile(
                      dense: true,
                      onTap: () => showReportDetail(context, r, '${r['test_name']} · ${r['check_date']}'),
                      leading: Icon(
                        (r['result'] ?? '') == 'fail' ? Icons.cancel_outlined : Icons.check_circle_outline,
                        color: (r['result'] ?? '') == 'fail' ? GhazlTheme.danger : Colors.green,
                        size: 20,
                      ),
                      title: Text(
                        '${r['test_name']} = ${r['value']}',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        [
                          if ((r['machine_name'] ?? '').toString().isNotEmpty) r['machine_name'].toString(),
                          if ((r['product'] ?? '').toString().isNotEmpty) 'صنف: ${r['product']}',
                          if ((r['lot_no'] ?? '').toString().isNotEmpty) 'لوط: ${r['lot_no']}',
                          (r['check_date'] ?? '').toString(),
                        ].join(' · '),
                        style: const TextStyle(fontSize: 11, color: GhazlTheme.muted),
                      ),
                      trailing: canDelete
                          ? IconButton(
                              onPressed: _busy ? null : () => _delete((r['id'] ?? '').toString()),
                              icon: const Icon(Icons.delete_outline, size: 18, color: GhazlTheme.danger),
                            )
                          : null,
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
