import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';
import 'stock_admin_screen.dart' show unitAr;

/// بطاقة صنف: الرصيد والحد والحركات.
class ItemDetailScreen extends ConsumerStatefulWidget {
  const ItemDetailScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends ConsumerState<ItemDetailScreen> {
  late Future<Map<String, dynamic>?> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Map<String, dynamic>?> _load() async {
    final api = ref.read(apiClientProvider);
    final raw = await api.get('/items');
    final items = (raw as List? ?? const []).whereType<Map<String, dynamic>>().toList();
    Map<String, dynamic>? item;
    for (final i in items) {
      if ((i['id'] ?? '').toString() == widget.id) item = i;
    }
    if (item == null) return null;
    final movesRaw = await api.get('/moves');
    final moves = (movesRaw is Map ? movesRaw['moves'] : movesRaw as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .where((m) => (m['item_id'] ?? '').toString() == widget.id)
        .toList();
    return {...item, '_moves': moves};
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GhazlTheme.bg,
      appBar: AppBar(title: const Text('صنف')),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('${snap.error}', style: const TextStyle(color: GhazlTheme.danger)));
          }
          final item = snap.data;
          if (item == null) return const Center(child: Text('الصنف مش موجود'));
          final moves = (item['_moves'] as List? ?? const []).cast<Map<String, dynamic>>();
          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text((item['name'] ?? '').toString(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(
                        '${item['warehouse_name'] ?? ''} · ${unitAr[(item['unit'] ?? '').toString()] ?? item['unit']}',
                        style: const TextStyle(fontSize: 12, color: GhazlTheme.muted),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _stat('الرصيد', '${item['balance'] ?? 0}'),
                          const SizedBox(width: 20),
                          _stat('حد الطلب', item['reorder_point'] == null ? '—' : '${item['reorder_point']}'),
                          const SizedBox(width: 20),
                          _stat('لوتات محجوزة', '${item['quarantine_lots'] ?? 0}'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text('الحركات', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              if (moves.isEmpty) const Text('مفيش حركات', style: TextStyle(fontSize: 12, color: GhazlTheme.muted)),
              for (final m in moves.take(60))
                Card(
                  child: ListTile(
                    dense: true,
                    leading: Icon(
                      (m['dir'] ?? '') == 'in' ? Icons.south_west : Icons.north_east,
                      size: 18,
                      color: (m['dir'] ?? '') == 'in' ? Colors.green : GhazlTheme.danger,
                    ),
                    title: Text('${m['qty']} ${unitAr[(item['unit'] ?? '').toString()] ?? ''}',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      [
                        if ((m['reason'] ?? '').toString().isNotEmpty) m['reason'].toString(),
                        if ((m['ref'] ?? '').toString().isNotEmpty) m['ref'].toString(),
                        (m['created_by'] ?? '').toString(),
                        (m['created_at'] ?? '').toString().replaceAll('T', ' ').split('.').first,
                      ].join(' · '),
                      style: const TextStyle(fontSize: 10.5, color: GhazlTheme.muted),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _stat(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: GhazlTheme.navy)),
          Text(label, style: const TextStyle(fontSize: 10.5, color: GhazlTheme.muted)),
        ],
      );
}
