import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';

const unitAr = <String, String>{
  'bale': 'بالة',
  'kg': 'كجم',
  'cone': 'كونة',
  'piece': 'قطعة',
  'liter': 'لتر',
};

const whKindAr = <String, String>{
  'raw': 'خام',
  'yarn': 'غزل',
  'spares': 'قطع غيار',
  'general': 'عام',
};

/// إدارة المخازن: المخازن والأصناف (إضافة للمدير).
class StockAdminScreen extends ConsumerStatefulWidget {
  const StockAdminScreen({super.key});

  @override
  ConsumerState<StockAdminScreen> createState() => _StockAdminScreenState();
}

class _StockAdminScreenState extends ConsumerState<StockAdminScreen> {
  late Future<List<Map<String, dynamic>>> _whs;
  late Future<List<Map<String, dynamic>>> _items;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _whs = _loadWh();
    _items = _loadItems();
  }

  ApiClient get _api => ref.read(apiClientProvider);

  Future<List<Map<String, dynamic>>> _loadWh() async {
    final raw = await _api.get('/warehouses');
    return (raw as List? ?? const []).whereType<Map<String, dynamic>>().toList();
  }

  Future<List<Map<String, dynamic>>> _loadItems() async {
    final raw = await _api.get('/items');
    return (raw as List? ?? const []).whereType<Map<String, dynamic>>().toList();
  }

  void _reload() => setState(() {
        _whs = _loadWh();
        _items = _loadItems();
      });

  void _snack(String t, {bool bad = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t), backgroundColor: bad ? GhazlTheme.danger : GhazlTheme.navy),
    );
  }

  Future<void> _addWarehouse() async {
    final name = TextEditingController();
    String kind = 'general';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: const Text('مخزن جديد'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المخزن')),
              const SizedBox(height: 10),
              DropdownButton<String>(
                value: kind,
                isExpanded: true,
                items: whKindAr.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                onChanged: (v) => setSt(() => kind = v ?? kind),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('إضافة')),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      await _api.post('/warehouses', body: {'name': name.text.trim(), 'kind': kind});
      _reload();
    } on ApiException catch (e) {
      _snack(e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addItem(List<Map<String, dynamic>> whs) async {
    if (whs.isEmpty) {
      _snack('اعمل مخزن الأول', bad: true);
      return;
    }
    final name = TextEditingController();
    final rp = TextEditingController();
    String wid = (whs.first['id'] ?? '').toString();
    String unit = 'kg';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: const Text('صنف جديد'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم الصنف')),
                const SizedBox(height: 8),
                DropdownButton<String>(
                  value: wid,
                  isExpanded: true,
                  items: whs.map((w) => DropdownMenuItem(value: (w['id'] ?? '').toString(), child: Text((w['name'] ?? '').toString()))).toList(),
                  onChanged: (v) => setSt(() => wid = v ?? wid),
                ),
                const SizedBox(height: 8),
                DropdownButton<String>(
                  value: unit,
                  isExpanded: true,
                  items: unitAr.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                  onChanged: (v) => setSt(() => unit = v ?? unit),
                ),
                const SizedBox(height: 8),
                TextField(controller: rp, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'حد الطلب (اختياري)')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('إضافة')),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      await _api.post('/items', body: {
        'warehouse_id': wid,
        'name': name.text.trim(),
        'unit': unit,
        if (rp.text.trim().isNotEmpty) 'reorder_point': rp.text.trim(),
      });
      _reload();
    } on ApiException catch (e) {
      _snack(e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    final isManager = me?.isManager ?? false;
    return Scaffold(
      backgroundColor: GhazlTheme.bg,
      appBar: AppBar(
        title: const Text('إدارة المخازن'),
        actions: [IconButton(onPressed: _busy ? null : _reload, icon: const Icon(Icons.refresh))],
      ),
      body: FutureBuilder<List<List<Map<String, dynamic>>>>(
        future: Future.wait<List<Map<String, dynamic>>>([_whs, _items]),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('${snap.error}', style: const TextStyle(color: GhazlTheme.danger)));
          }
          final whs = snap.data![0];
          final items = snap.data![1];
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Row(
                children: [
                  const Text('المخازن', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  if (isManager) TextButton.icon(onPressed: _busy ? null : _addWarehouse, icon: const Icon(Icons.add, size: 18), label: const Text('مخزن')),
                ],
              ),
              if (whs.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('مفيش مخازن')),
              for (final w in whs)
                Card(
                  child: ListTile(
                    dense: true,
                    leading: const Icon(Icons.warehouse_outlined, size: 20),
                    title: Text((w['name'] ?? '').toString(), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    subtitle: Text(whKindAr[(w['kind'] ?? '').toString()] ?? '', style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                  ),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('الأصناف', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  if (isManager) TextButton.icon(onPressed: _busy ? null : () => _addItem(whs), icon: const Icon(Icons.add, size: 18), label: const Text('صنف')),
                ],
              ),
              if (items.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('مفيش أصناف')),
              for (final i in items)
                Card(
                  child: ListTile(
                    dense: true,
                    title: Text((i['name'] ?? '').toString(), style: const TextStyle(fontSize: 12.5)),
                    subtitle: Text(
                      '${i['warehouse_name'] ?? ''} · ${unitAr[(i['unit'] ?? '').toString()] ?? i['unit']}',
                      style: const TextStyle(fontSize: 11, color: GhazlTheme.muted),
                    ),
                    trailing: Text(
                      '${i['balance'] ?? 0}',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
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
