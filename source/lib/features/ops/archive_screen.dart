import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/session.dart';
import 'report_actions.dart';

/// الأرشيف والجرد: تقارير الورديات السابقة، جرد المخزون، واللوتات.
class ArchiveScreen extends ConsumerStatefulWidget {
  const ArchiveScreen({super.key});

  @override
  ConsumerState<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends ConsumerState<ArchiveScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  late Future<List<Map<String, dynamic>>> _reports;
  late Future<List<Map<String, dynamic>>> _counts;
  late Future<List<Map<String, dynamic>>> _lots;
  final _q = TextEditingController();

  @override
  void initState() {
    super.initState();
    _reports = _load('/reports');
    _counts = _load('/counts');
    _lots = _load('/lots');
  }

  @override
  void dispose() {
    _tabs.dispose();
    _q.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _load(String path) async {
    final raw = await ref.read(apiClientProvider).get(path);
    final list = raw is Map
        ? (raw['reports'] ?? raw['counts'] ?? raw['lots'] ?? raw['rows'] ?? const [])
        : (raw ?? const []);
    return (list as List? ?? const []).whereType<Map<String, dynamic>>().toList();
  }

  void _reload() => setState(() {
        _reports = _load('/reports');
        _counts = _load('/counts');
        _lots = _load('/lots');
      });

  Widget _list(Future<List<Map<String, dynamic>>> f, String titleKey, String subKey, {String? pdfPath}) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: f,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(child: Text('${snap.error}', style: const TextStyle(color: GhazlTheme.danger)));
        }
        var rows = snap.data ?? const <Map<String, dynamic>>[];
        final q = _q.text.trim();
        if (q.isNotEmpty) {
          rows = rows.where((r) => r.values.any((v) => v.toString().contains(q))).toList();
        }
        if (rows.isEmpty) return const Center(child: Text('مفيش بيانات'));
        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: rows.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final r = rows[i];
            final rid = (r['id'] ?? r['report_id'] ?? '').toString();
            final rowTitle =
                (r[titleKey] ?? r['title'] ?? r['summary'] ?? r['item_name'] ?? r['lot_no'] ?? '').toString();
            return GhazlCard(
              padding: const EdgeInsets.all(12),
              onTap: () => showReportDetail(context, r, rowTitle),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (r[titleKey] ?? r['title'] ?? r['summary'] ?? r['item_name'] ?? r['lot_no'] ?? '').toString(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      if ((r[subKey] ?? '').toString().isNotEmpty) r[subKey].toString(),
                      if ((r['warehouse_name'] ?? '').toString().isNotEmpty) r['warehouse_name'].toString(),
                      (r['created_at'] ?? r['report_date'] ?? r['count_date'] ?? '').toString().split('T').first,
                    ].join(' · '),
                    style: TextStyle(fontSize: 10.5, color: Theme.of(context).textTheme.bodySmall?.color),
                  ),
                  const SizedBox(height: 4),
                  ReportActions(
                    row: r,
                    title: rowTitle,
                    pdfPath: pdfPath,
                    pdfQuery: pdfPath == null || rid.isEmpty ? null : {'id': rid},
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('الأرشيف والجرد'),
        actions: [IconButton(onPressed: _reload, icon: const Icon(Icons.refresh))],
        bottom: TabBar(
          controller: _tabs,
          labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          tabs: const [Tab(text: 'تقارير'), Tab(text: 'جرد'), Tab(text: 'لوتات')],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: TextField(
              controller: _q,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search, size: 20),
                hintText: 'ابحث…',
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _list(_reports, 'shift', 'department', pdfPath: '/reports/pdf'),
                _list(_counts, 'item_name', 'item_unit'),
                _list(_lots, 'lot_no', 'item_name'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
