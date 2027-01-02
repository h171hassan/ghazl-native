import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';

/// المخزون: اللوتات والحجر (قبول/رفض الجودة) والصرف FIFO والجرد.
/// نفس منطق صفحة المخازن في الموقع القديم بالحرف.
class StockLotsScreen extends ConsumerStatefulWidget {
  const StockLotsScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  ConsumerState<StockLotsScreen> createState() => _StockLotsScreenState();
}

class _StockLotsScreenState extends ConsumerState<StockLotsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs =
      TabController(length: 4, vsync: this, initialIndex: widget.initialTab.clamp(0, 3));

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.watch(apiClientProvider);
    final me = ref.watch(sessionProvider).value;
    return Scaffold(
      appBar: AppBar(
        title: const Text('لوتات المخزون والجرد'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() {}),
          ),
        ],
      ),
      backgroundColor: GhazlTheme.bg,
      body: Column(
        children: [
          Material(
            color: Colors.white,
            child: TabBar(
              controller: _tabs,
              isScrollable: true,
              labelColor: GhazlTheme.navy,
              unselectedLabelColor: GhazlTheme.muted,
              indicatorColor: GhazlTheme.navy,
              labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              tabs: const [
                Tab(text: 'اللوتات'),
                Tab(text: 'الحجر والجودة'),
                Tab(text: 'الصرف FIFO'),
                Tab(text: 'الجرد'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _LotsTab(api: api, isManager: me?.isManager ?? false),
                _QuarantineTab(api: api),
                _FifoTab(api: api),
                _CountTab(api: api),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Item {
  _Item(this.id, this.name, this.unit, this.warehouseId);
  final String id;
  final String name;
  final String unit;
  final String warehouseId;
  static _Item from(dynamic j) => _Item(
        (j['id'] ?? '').toString(),
        (j['name'] ?? '').toString(),
        (j['unit'] ?? '').toString(),
        (j['warehouse_id'] ?? '').toString(),
      );
}

Future<List<_Item>> _loadItems(ApiClient api) async {
  final raw = await api.get('/items');
  if (raw is! List) return const [];
  return raw.whereType<Map>().map((e) => _Item.from(e)).toList();
}

Future<List<dynamic>> _loadLots(ApiClient api) async {
  final raw = await api.get('/lots');
  return raw is List ? raw : const [];
}

const _statusAr = {
  'quarantine': 'محجور',
  'accepted': 'مقبول',
  'rejected': 'مرفوض',
};

/* ---------- اللوتات ---------- */
class _LotsTab extends StatefulWidget {
  const _LotsTab({required this.api, required this.isManager});
  final ApiClient api;
  final bool isManager;

  @override
  State<_LotsTab> createState() => _LotsTabState();
}

class _LotsTabState extends State<_LotsTab> {
  late Future<(List<_Item>, List<dynamic>)> _f = _load();

  Future<(List<_Item>, List<dynamic>)> _load() async =>
      (await _loadItems(widget.api), await _loadLots(widget.api));

  void _reload() => setState(() => _f = _load());

  Future<void> _receive(List<_Item> items) async {
    if (items.isEmpty) return;
    final lotNo = TextEditingController();
    final qty = TextEditingController();
    final note = TextEditingController();
    String itemId = items.first.id;
    var accept = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('استلام لوت جديد'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: itemId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'الصنف'),
                  items: [
                    for (final i in items)
                      DropdownMenuItem(value: i.id, child: Text(i.name, style: const TextStyle(fontSize: 13))),
                  ],
                  onChanged: (v) => setSt(() => itemId = v ?? itemId),
                ),
                TextField(controller: lotNo, decoration: const InputDecoration(labelText: 'رقم اللوت (اختياري)')),
                TextField(
                  controller: qty,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'الكمية'),
                ),
                TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)')),
                CheckboxListTile(
                  value: accept,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('قبول فوري بدون حجر', style: TextStyle(fontSize: 13)),
                  onChanged: (v) => setSt(() => accept = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تسجيل الاستلام')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.post('/lots', body: {
        'item_id': itemId,
        'lot_no': lotNo.text.trim(),
        'qty': num.tryParse(qty.text.trim()) ?? 0,
        'note': note.text.trim(),
        'accept': accept,
      });
      _reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذّر الاستلام: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(List<_Item>, List<dynamic>)>(
      future: _f,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(child: Text('${snap.error}', style: const TextStyle(color: GhazlTheme.danger)));
        }
        final items = snap.data!.$1;
        final lots = snap.data!.$2;
        final byId = {for (final i in items) i.id: i};
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (widget.isManager)
                GhazlCard(
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text('استلام لوت جديد يدخل الحجر لحد ما الجودة تعتمده',
                            style: TextStyle(fontSize: 12, color: GhazlTheme.muted, height: 1.4)),
                      ),
                      FilledButton(
                        onPressed: () => _receive(items),
                        child: const Text('استلام'),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              if (lots.isEmpty)
                const GhazlCard(child: Text('لا لوتات مسجلة بعد', style: TextStyle(fontSize: 13)))
              else
                for (final l in lots)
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
                                  '${byId[(l['item_id'] ?? '').toString()]?.name ?? (l['item_id'] ?? '')} — ${l['lot_no'] ?? ''}',
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: switch ((l['status'] ?? '').toString()) {
                                    'accepted' => Colors.green.withValues(alpha: 0.12),
                                    'rejected' => Colors.red.withValues(alpha: 0.12),
                                    _ => Colors.orange.withValues(alpha: 0.15),
                                  },
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  _statusAr[(l['status'] ?? '').toString()] ?? (l['status'] ?? '').toString(),
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'استلام: ${(l['received_at'] ?? '').toString().split('T').first} · '
                            'كمية: ${l['qty_initial'] ?? ''} · رصيد: ${l['balance'] ?? 0}',
                            style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted),
                            textDirection: TextDirection.rtl,
                          ),
                          if ((l['note'] ?? '').toString().isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(l['note'].toString(),
                                  style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                            ),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

/* ---------- الحجر ---------- */
class _QuarantineTab extends StatefulWidget {
  const _QuarantineTab({required this.api});
  final ApiClient api;
  @override
  State<_QuarantineTab> createState() => _QuarantineTabState();
}

class _QuarantineTabState extends State<_QuarantineTab> {
  late Future<(List<_Item>, List<dynamic>)> _f = _load();
  Future<(List<_Item>, List<dynamic>)> _load() async =>
      (await _loadItems(widget.api), await _loadLots(widget.api));
  void _reload() => setState(() => _f = _load());

  Future<void> _review(String id, String decision) async {
    var note = '';
    if (decision == 'rejected') {
      final c = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('سبب الرفض'),
          content: TextField(controller: c, decoration: const InputDecoration(labelText: 'السبب (مطلوب)')),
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
      await widget.api.post('/lots/review', body: {'id': id, 'decision': decision, 'note': note});
      _reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذّر الاعتماد: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(List<_Item>, List<dynamic>)>(
      future: _f,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(child: Text('${snap.error}', style: const TextStyle(color: GhazlTheme.danger)));
        }
        final items = snap.data!.$1;
        final byId = {for (final i in items) i.id: i};
        final quar = snap.data!.$2.where((l) => (l['status'] ?? '') == 'quarantine').toList();
        if (quar.isEmpty) {
          return const Center(child: Text('لا لوتات محجورة', style: TextStyle(fontSize: 13)));
        }
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            for (final l in quar)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GhazlCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${byId[(l['item_id'] ?? '').toString()]?.name ?? ''} — ${l['lot_no'] ?? ''}',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'كمية: ${l['qty_initial'] ?? ''} · استلام: ${(l['received_at'] ?? '').toString().split('T').first}',
                        style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          FilledButton(
                            onPressed: () => _review(l['id'].toString(), 'accepted'),
                            child: const Text('قبول'),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: () => _review(l['id'].toString(), 'rejected'),
                            child: const Text('رفض'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/* ---------- الصرف FIFO ---------- */
class _FifoTab extends StatefulWidget {
  const _FifoTab({required this.api});
  final ApiClient api;
  @override
  State<_FifoTab> createState() => _FifoTabState();
}

class _FifoTabState extends State<_FifoTab> {
  late Future<List<_Item>> _f = _loadItems(widget.api);
  String? _itemId;
  Map<String, dynamic>? _fifo;
  final _qty = TextEditingController();
  final _reason = TextEditingController();
  String? _msg;
  bool _busy = false;

  @override
  void dispose() {
    _qty.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _showFifo(String itemId) async {
    setState(() {
      _itemId = itemId;
      _fifo = null;
      _msg = null;
    });
    try {
      final r = await widget.api.get('/stock/fifo', query: {'item_id': itemId});
      if (!mounted) return;
      setState(() => _fifo = (r is Map) ? r.cast<String, dynamic>() : null);
    } catch (_) {}
  }

  Future<void> _issue() async {
    final lots = (_fifo?['lots'] as List?) ?? const [];
    if (lots.isEmpty) {
      setState(() => _msg = 'لا لوتات مقبولة للصرف');
      return;
    }
    final q = num.tryParse(_qty.text.trim());
    if (q == null || q <= 0) {
      setState(() => _msg = 'اكتب كمية صحيحة');
      return;
    }
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      await widget.api.post('/moves', body: {
        'item_id': _itemId,
        'lot_id': (lots.first as Map)['id'],
        'dir': 'out',
        'qty': q,
        'reason': _reason.text.trim(),
      });
      if (!mounted) return;
      setState(() {
        _msg = 'تم الصرف من اللوت ${(lots.first as Map)['lot_no'] ?? ''}';
        _qty.clear();
        _reason.clear();
      });
      await _showFifo(_itemId!);
    } catch (e) {
      if (mounted) setState(() => _msg = 'تعذّر الصرف: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<_Item>>(
      future: _f,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = snap.data ?? const <_Item>[];
        final lots = (_fifo?['lots'] as List?) ?? const [];
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            GhazlCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('صرف من المخزون (FIFO — أقدم لوت مقبول أولًا)',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: _itemId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'الصنف'),
                    items: [
                      for (final i in items)
                        DropdownMenuItem(value: i.id, child: Text(i.name, style: const TextStyle(fontSize: 13))),
                    ],
                    onChanged: (v) {
                      if (v != null) _showFifo(v);
                    },
                  ),
                  if (lots.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'اللوت المقترح: ${(lots.first as Map)['lot_no'] ?? ''} · رصيد ${(lots.first as Map)['balance'] ?? 0}',
                      style: const TextStyle(fontSize: 12, color: GhazlTheme.muted),
                    ),
                  ],
                  const SizedBox(height: 8),
                  TextField(
                    controller: _qty,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'الكمية'),
                  ),
                  TextField(
                    controller: _reason,
                    decoration: const InputDecoration(labelText: 'سبب الصرف'),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _busy || _itemId == null ? null : _issue,
                      child: const Text('صرف'),
                    ),
                  ),
                  if (_msg != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_msg!, style: const TextStyle(fontSize: 12)),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/* ---------- الجرد ---------- */
class _CountTab extends StatefulWidget {
  const _CountTab({required this.api});
  final ApiClient api;
  @override
  State<_CountTab> createState() => _CountTabState();
}

class _CountTabState extends State<_CountTab> {
  late Future<List<_Item>> _f = _loadItems(widget.api);
  String? _itemId;
  final _qty = TextEditingController();
  final _note = TextEditingController();
  String? _msg;
  bool _busy = false;

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save(List<_Item> items) async {
    final item = items.firstWhere((i) => i.id == _itemId, orElse: () => items.first);
    final q = num.tryParse(_qty.text.trim());
    if (q == null) {
      setState(() => _msg = 'اكتب الكمية المعدودة');
      return;
    }
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      final r = await widget.api.post('/counts', body: {
        'warehouse_id': item.warehouseId,
        'item_id': item.id,
        'counted_qty': q,
        'note': _note.text.trim(),
      });
      final j = (r is Map) ? r : const {};
      if (!mounted) return;
      setState(() {
        _msg = 'سُجّل الجرد — رصيد النظام ${j['system_qty']} · المعدود ${j['counted_qty']} · '
            'الفرق ${j['diff']}${(j['diff'] ?? 0) == 0 ? '' : ' (اتسجلت حركة تسوية)'}';
        _qty.clear();
        _note.clear();
      });
    } catch (e) {
      if (mounted) setState(() => _msg = 'تعذّر تسجيل الجرد: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<_Item>>(
      future: _f,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = snap.data ?? const <_Item>[];
        if (items.isEmpty) {
          return const Center(child: Text('لا أصناف', style: TextStyle(fontSize: 13)));
        }
        _itemId ??= items.first.id;
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            GhazlCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('جرد المخزون في أي وقت',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: _itemId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'الصنف'),
                    items: [
                      for (final i in items)
                        DropdownMenuItem(value: i.id, child: Text(i.name, style: const TextStyle(fontSize: 13))),
                    ],
                    onChanged: (v) => setState(() => _itemId = v),
                  ),
                  TextField(
                    controller: _qty,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'الكمية الفعلية المعدودة'),
                  ),
                  TextField(
                    controller: _note,
                    decoration: const InputDecoration(labelText: 'ملاحظة الجرد'),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _busy ? null : () => _save(items),
                      child: const Text('تسجيل الجرد'),
                    ),
                  ),
                  if (_msg != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_msg!, style: const TextStyle(fontSize: 12)),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
