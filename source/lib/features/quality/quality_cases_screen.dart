import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../ops/report_actions.dart';
import '../../core/session.dart';

/// قائمة حالات الجودة: كل الحالات بحالة ملوّنة، والضغط يفتح التفاصيل.
class QualityCasesScreen extends ConsumerStatefulWidget {
  const QualityCasesScreen({super.key});

  @override
  ConsumerState<QualityCasesScreen> createState() => _QualityCasesScreenState();
}

class _QualityCasesScreenState extends ConsumerState<QualityCasesScreen> {
  late Future<List<Map<String, dynamic>>> _future;
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final raw = await ref.read(apiClientProvider).get('/records');
    return (raw as List? ?? const []).whereType<Map<String, dynamic>>().toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('حالات الجودة'),
        actions: [IconButton(onPressed: () => setState(() => _future = _load()), icon: const Icon(Icons.refresh))],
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
          final list = _filter == 'all' ? all : all.where((r) => (r['status'] ?? 'open') == _filter).toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'all', label: Text('الكل')),
                    ButtonSegment(value: 'open', label: Text('مفتوحة')),
                    ButtonSegment(value: 'closed', label: Text('مغلقة')),
                  ],
                  selected: {_filter},
                  onSelectionChanged: (s) => setState(() => _filter = s.first),
                  style: ButtonStyle(
                    textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? const Center(child: Text('مفيش حالات'))
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final r = list[i];
                          final closed = (r['status'] ?? '') == 'closed';
                          return GhazlCard(
                            onTap: () => context.push('/quality/cases/${r['id']}'),
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                IconTile(
                                  icon: closed ? Icons.check_circle_outline : Icons.error_outline,
                                  color: closed ? const Color(0xFF15803D) : GhazlTheme.danger,
                                  size: 38,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text((r['summary'] ?? '').toString(),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${r['stage'] ?? ''} · ${(r['created_at'] ?? '').toString().split('T').first}',
                                        style: TextStyle(fontSize: 10.5, color: Theme.of(context).textTheme.bodySmall?.color),
                                      ),
                                      ReportActions(
                                        row: r,
                                        title: (r['summary'] ?? 'حالة جودة').toString(),
                                        pdfPath: '/quality/cases/${r['id']}/pdf',
                                      ),
                                    ],
                                  ),
                                ),
                                StatusPill(closed ? 'مغلقة' : 'مفتوحة',
                                    color: closed ? const Color(0xFF15803D) : GhazlTheme.danger),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
