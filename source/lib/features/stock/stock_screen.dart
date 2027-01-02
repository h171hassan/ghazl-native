import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/export_service.dart';
import '../../core/session.dart';
import '../../data/models/ops.dart';
import '../../app/ui.dart';

/// المخازن: أرصدة الأصناف مع تنبيه الحد الأدنى، وحركة الاستلام والصرف.
class StockScreen extends ConsumerStatefulWidget {
  const StockScreen({super.key, this.initialFilter = ''});

  /// فلتر ابتدائي: 'low' = أصناف تحت حد الطلب.
  final String initialFilter;

  @override
  ConsumerState<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends ConsumerState<StockScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  late Future<({List<StockItem> items, List<StockMove> moves})> _future;
  final _search = TextEditingController();
  late bool _lowOnly = widget.initialFilter == 'low';

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<({List<StockItem> items, List<StockMove> moves})> _load() async {
    final api = ref.read(apiClientProvider);
    final itemsRaw = await api.get('/items');
    final items = ((itemsRaw is Map ? itemsRaw['items'] : itemsRaw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(StockItem.fromJson)
        .toList();
    final movesRaw = await api.get('/moves');
    final moves = ((movesRaw is Map ? movesRaw['moves'] : movesRaw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(StockMove.fromJson)
        .toList();
    return (items: items, moves: moves);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _move(StockItem item) async {
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _MoveDialog(item: item),
    );
    if (res == null) return;
    try {
      await ref.read(apiClientProvider).post('/moves', body: res);
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتسجلت الحركة')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  /// اقتراحات الشراء: الأصناف اللي وصلت أو تحت حد الطلب (GET /stock/suggested).
  Future<void> _suggested() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final raw = await ref.read(apiClientProvider).get('/stock/suggested');
      final rows = (raw is Map ? (raw['items'] ?? raw['rows']) : raw);
      final list = (rows is List) ? rows : const [];
      if (!mounted) return;
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (_) => list.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Text('مفيش أصناف تحت حد الطلب', style: TextStyle(fontSize: 13)),
              )
            : ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  const Text('اقتراحات الشراء', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  for (final r in list.whereType<Map>())
                    ListTile(
                      dense: true,
                      title: Text((r['name'] ?? r['item_name'] ?? '').toString(),
                          style: const TextStyle(fontSize: 13)),
                      subtitle: Text('الرصيد ${r['balance'] ?? '-'} · حد الطلب ${r['reorder_point'] ?? '-'}',
                          style: const TextStyle(fontSize: 11.5)),
                    ),
                ],
              ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذر التحميل: $e')));
    }
  }

  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    final canMove = me?.isManager == true || me?.role == 'production';
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('المخازن'), actions: [
        IconButton(onPressed: () => context.push('/stock/admin'), icon: const Icon(Icons.tune), tooltip: 'إدارة المخازن'),
        IconButton(onPressed: () => context.push('/stock/move'), icon: const Icon(Icons.swap_horiz), tooltip: 'استلام وصرف'),
        IconButton(onPressed: () => context.push('/stock/lots'), icon: const Icon(Icons.qr_code_2), tooltip: 'اللوتات والجرد'),
        IconButton(onPressed: _suggested, icon: const Icon(Icons.shopping_cart_outlined), tooltip: 'اقتراحات الشراء'),
        PdfButton(api: ref.read(apiClientProvider), path: '/stock/pdf', filename: 'stock', tooltip: 'تقرير المخزون PDF'),
        ExportButton(
          api: ref.read(apiClientProvider),
          kind: 'stock',
          label: 'تقرير المخزون (Excel)',
          tooltip: 'تقرير المخزون (Excel)',
        ),
      ]),
      body: Column(
      children: [
        Material(
          color: Colors.white,
          child: TabBar(
            controller: _tabs,
            labelColor: GhazlTheme.navy,
            unselectedLabelColor: GhazlTheme.muted,
            indicatorColor: GhazlTheme.navy,
            labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            tabs: const [Tab(text: 'الأصناف والأرصدة'), Tab(text: 'حركة المخزن')],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _itemsTab(canMove),
              _movesTab(),
            ],
          ),
        ),
      ],
      ),
    );
  }

  Widget _itemsTab(bool canMove) {
    return FutureBuilder<({List<StockItem> items, List<StockMove> moves})>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${snap.error}', textAlign: TextAlign.center, style: const TextStyle(color: GhazlTheme.danger)),
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: _reload, child: const Text('جرّب تاني')),
                ],
              ),
            ),
          );
        }
        final all = snap.data?.items ?? const <StockItem>[];
        final q = _search.text.trim();
        final items = all.where((i) {
          if (_lowOnly && !i.low) return false;
          if (q.isNotEmpty && !i.name.contains(q) && !i.warehouseName.contains(q)) return false;
          return true;
        }).toList();
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'ابحث بالصنف أو المخزن',
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: GhazlTheme.line),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  FilterChip(
                    label: Text('تحت الحد (${all.where((i) => i.low).length})',
                        style: const TextStyle(fontSize: 11.5)),
                    selected: _lowOnly,
                    onSelected: (v) => setState(() => _lowOnly = v),
                  ),
                  const Spacer(),
                  Text('${items.length} صنف', style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                ],
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? const Center(child: Text('مفيش أصناف مطابقة'))
                  : RefreshIndicator(
                      onRefresh: () async => _reload(),
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 20),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final it = items[i];
                          return Card(
                            child: ListTile(
                              leading: Icon(
                                it.low ? Icons.warning_amber_rounded : Icons.inventory_2_outlined,
                                color: it.low ? GhazlTheme.danger : GhazlTheme.navy,
                              ),
                              title: Text(it.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                '${it.warehouseName}'
                                '${it.reorderPoint != null ? ' · حد أدنى ${it.reorderPoint}' : ''}'
                                '${it.quarantineLots > 0 ? ' · ${it.quarantineLots} لوط محجوز' : ''}',
                                style: const TextStyle(fontSize: 11, color: GhazlTheme.muted),
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text('${it.balance}',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: it.low ? GhazlTheme.danger : GhazlTheme.ink,
                                      )),
                                  Text(it.unit, style: const TextStyle(fontSize: 10, color: GhazlTheme.muted)),
                                ],
                              ),
                              onTap: canMove ? () => _move(it) : null,
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _movesTab() {
    return FutureBuilder<({List<StockItem> items, List<StockMove> moves})>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(child: Text('${snap.error}', style: const TextStyle(color: GhazlTheme.danger)));
        }
        final moves = snap.data?.moves ?? const <StockMove>[];
        if (moves.isEmpty) return const Center(child: Text('مفيش حركات'));
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: moves.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final m = moves[i];
              return Card(
                child: ListTile(
                  dense: true,
                  leading: Icon(
                    m.isIn ? Icons.south_west : Icons.north_east,
                    color: m.isIn ? Colors.green.shade700 : GhazlTheme.danger,
                  ),
                  title: Text('${m.itemName} — ${m.qty} ${m.itemUnit}',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    '${m.createdAt} · ${m.warehouseName}'
                    '${m.lotNo.isNotEmpty ? ' · لوط ${m.lotNo}' : ''}'
                    '${m.reason.isNotEmpty ? ' · ${m.reason}' : ''}',
                    style: const TextStyle(fontSize: 11, color: GhazlTheme.muted),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _MoveDialog extends StatefulWidget {
  const _MoveDialog({required this.item});
  final StockItem item;

  @override
  State<_MoveDialog> createState() => _MoveDialogState();
}

class _MoveDialogState extends State<_MoveDialog> {
  final _qty = TextEditingController();
  final _reason = TextEditingController();
  final _ref = TextEditingController();
  String _dir = 'in';
  String? _error;

  @override
  void dispose() {
    _qty.dispose();
    _reason.dispose();
    _ref.dispose();
    super.dispose();
  }

  void _save() {
    final qty = double.tryParse(_qty.text.trim());
    if (qty == null || qty <= 0) {
      setState(() => _error = 'اكتب كمية صحيحة');
      return;
    }
    closeDialog(context, {
      'item_id': widget.item.id,
      'dir': _dir,
      'qty': qty,
      if (_reason.text.trim().isNotEmpty) 'reason': _reason.text.trim(),
      if (_ref.text.trim().isNotEmpty) 'ref': _ref.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.item.name),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('الرصيد الحالي: ${widget.item.balance} ${widget.item.unit}',
                style: const TextStyle(fontSize: 12, color: GhazlTheme.muted)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'in', label: Text('استلام'), icon: Icon(Icons.south_west, size: 16)),
                ButtonSegment(value: 'out', label: Text('صرف'), icon: Icon(Icons.north_east, size: 16)),
              ],
              selected: {_dir},
              onSelectionChanged: (s) => setState(() => _dir = s.first),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _qty,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: 'الكمية (${widget.item.unit})'),
            ),
            const SizedBox(height: 8),
            TextField(controller: _reason, decoration: const InputDecoration(labelText: 'السبب')),
            const SizedBox(height: 8),
            TextField(controller: _ref, decoration: const InputDecoration(labelText: 'مرجع (اختياري)')),
            if (_error != null) Text(_error!, style: const TextStyle(color: GhazlTheme.danger, fontSize: 12)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => closeDialog(context), child: const Text('إلغاء')),
        FilledButton(onPressed: _save, child: const Text('تسجيل')),
      ],
    );
  }
}
