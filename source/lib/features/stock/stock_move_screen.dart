import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';
import 'stock_admin_screen.dart' show unitAr;

/// استلام وصرف: حركة مخزن (وارد/صادر) على صنف.
class StockMoveScreen extends ConsumerStatefulWidget {
  const StockMoveScreen({super.key});

  @override
  ConsumerState<StockMoveScreen> createState() => _StockMoveScreenState();
}

class _StockMoveScreenState extends ConsumerState<StockMoveScreen> {
  late Future<List<Map<String, dynamic>>> _future;
  String? _itemId;
  String _dir = 'in';
  final _qty = TextEditingController();
  final _reason = TextEditingController();
  final _ref = TextEditingController();
  bool _busy = false;
  String? _msg;
  bool _bad = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _qty.dispose();
    _reason.dispose();
    _ref.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final raw = await ref.read(apiClientProvider).get('/items');
    return (raw as List? ?? const []).whereType<Map<String, dynamic>>().toList();
  }

  Future<void> _submit() async {
    if (_itemId == null) {
      setState(() {
        _msg = 'اختار الصنف';
        _bad = true;
      });
      return;
    }
    final qty = double.tryParse(_qty.text.trim());
    if (qty == null || qty <= 0) {
      setState(() {
        _msg = 'ادخل كمية صحيحة';
        _bad = true;
      });
      return;
    }
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      await ref.read(apiClientProvider).post('/moves', body: {
        'item_id': _itemId,
        'dir': _dir,
        'qty': qty,
        if (_reason.text.trim().isNotEmpty) 'reason': _reason.text.trim(),
        if (_ref.text.trim().isNotEmpty) 'ref': _ref.text.trim(),
      });
      setState(() {
        _msg = _dir == 'in' ? 'تم تسجيل الاستلام' : 'تم تسجيل الصرف';
        _bad = false;
        _qty.clear();
        _reason.clear();
        _ref.clear();
      });
      setState(() => _future = _load());
    } on ApiException catch (e) {
      setState(() {
        _msg = e.message;
        _bad = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GhazlTheme.bg,
      appBar: AppBar(title: const Text('استلام وصرف')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('${snap.error}', style: const TextStyle(color: GhazlTheme.danger)));
          }
          final items = snap.data ?? const <Map<String, dynamic>>[];
          if (items.isEmpty) {
            return const Center(child: Text('مفيش أصناف — اعمل صنف من إدارة المخازن'));
          }
          _itemId ??= (items.first['id'] ?? '').toString();
          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'in', label: Text('استلام'), icon: Icon(Icons.south_west, size: 16)),
                  ButtonSegment(value: 'out', label: Text('صرف'), icon: Icon(Icons.north_east, size: 16)),
                ],
                selected: {_dir},
                onSelectionChanged: (s) => setState(() => _dir = s.first),
              ),
              const SizedBox(height: 14),
              DropdownButton<String>(
                value: _itemId,
                isExpanded: true,
                items: items
                    .map((i) => DropdownMenuItem(
                          value: (i['id'] ?? '').toString(),
                          child: Text(
                            '${i['name']} — ${i['warehouse_name']} (${i['balance'] ?? 0} ${unitAr[(i['unit'] ?? '').toString()] ?? ''})',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ))
                    .toList(),
                onChanged: (v) => setState(() => _itemId = v),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _qty,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'الكمية'),
              ),
              const SizedBox(height: 10),
              TextField(controller: _reason, decoration: const InputDecoration(labelText: 'السبب (اختياري)')),
              const SizedBox(height: 10),
              TextField(controller: _ref, decoration: const InputDecoration(labelText: 'مرجع/إذن (اختياري)')),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(_dir == 'in' ? 'تسجيل استلام' : 'تسجيل صرف'),
              ),
              if (_msg != null) ...[
                const SizedBox(height: 12),
                Text(_msg!, style: TextStyle(fontSize: 12.5, color: _bad ? GhazlTheme.danger : Colors.green.shade700)),
              ],
            ],
          );
        },
      ),
    );
  }
}
