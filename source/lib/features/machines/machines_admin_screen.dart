import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/theme.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';

const machineTypeAr = <String, String>{
  'carding': 'كرد',
  'drawing': 'سحب',
  'roving': 'تفتيح',
  'spinning': 'غزل',
  'twisting': 'برم',
  'winding': 'لف',
  'general': 'عام',
};

/// إدارة الماكينات: إضافة/تعديل/حذف + ملصق QR لكل ماكينة.
class MachinesAdminScreen extends ConsumerStatefulWidget {
  const MachinesAdminScreen({super.key});

  @override
  ConsumerState<MachinesAdminScreen> createState() => _MachinesAdminScreenState();
}

class _MachinesAdminScreenState extends ConsumerState<MachinesAdminScreen> {
  late Future<List<Map<String, dynamic>>> _future;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  ApiClient get _api => ref.read(apiClientProvider);

  Future<List<Map<String, dynamic>>> _load() async {
    final raw = await _api.get('/machines');
    return (raw as List? ?? const []).whereType<Map<String, dynamic>>().toList();
  }

  void _reload() => setState(() => _future = _load());

  void _snack(String t, {bool bad = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t), backgroundColor: bad ? GhazlTheme.danger : GhazlTheme.navy),
    );
  }

  Future<void> _add() async {
    final name = TextEditingController();
    final pm = TextEditingController();
    final dept = TextEditingController();
    String type = 'spinning';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: const Text('ماكينة جديدة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم الماكينة')),
                const SizedBox(height: 8),
                DropdownButton<String>(
                  value: type,
                  isExpanded: true,
                  items: machineTypeAr.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                  onChanged: (v) => setSt(() => type = v ?? type),
                ),
                const SizedBox(height: 8),
                TextField(controller: pm, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'كل كام يوم صيانة (اختياري)')),
                const SizedBox(height: 8),
                TextField(controller: dept, decoration: const InputDecoration(labelText: 'القسم (اختياري)')),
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
      await _api.post('/machines', body: {
        'name': name.text.trim(),
        'machine_type': type,
        if (pm.text.trim().isNotEmpty) 'pm_interval_days': pm.text.trim(),
        if (dept.text.trim().isNotEmpty) 'department': dept.text.trim(),
      });
      _reload();
    } on ApiException catch (e) {
      _snack(e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rename(Map<String, dynamic> m) async {
    final name = TextEditingController(text: (m['name'] ?? '').toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تعديل الاسم'),
        content: TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم الماكينة')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      await _api.post('/machines/update', body: {'id': m['id'], 'name': name.text.trim()});
      _reload();
    } on ApiException catch (e) {
      _snack(e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(Map<String, dynamic> m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف الماكينة'),
        content: Text('هيتم حذف "${m['name']}" من القائمة. الماكينات اللي عليها سجل صيانة مش بتتحذف.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: GhazlTheme.danger),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _api.post('/machines/delete', body: {'id': m['id']});
      _reload();
    } on ApiException catch (e) {
      _snack(e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showQr(Map<String, dynamic> m) {
    final code = (m['id'] ?? '').toString();
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text((m['name'] ?? '').toString()),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(12),
              child: QrImageView(data: code, size: 200, version: QrVersions.auto),
            ),
            const SizedBox(height: 10),
            Text(machineTypeAr[(m['machine_type'] ?? '').toString()] ?? '', style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
            Text(code, style: const TextStyle(fontSize: 9.5, color: GhazlTheme.muted), textDirection: TextDirection.ltr),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('إغلاق'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    final canEdit = me?.role == 'manager' || me?.role == 'maintenance';
    return Scaffold(
      backgroundColor: GhazlTheme.bg,
      appBar: AppBar(
        title: const Text('إدارة الماكينات'),
        actions: [
          IconButton(onPressed: _busy ? null : _reload, icon: const Icon(Icons.refresh)),
          if (canEdit) IconButton(onPressed: _busy ? null : _add, icon: const Icon(Icons.add)),
        ],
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
          final rows = snap.data ?? const <Map<String, dynamic>>[];
          if (rows.isEmpty) return const Center(child: Text('مفيش ماكينات'));
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: rows.length,
            itemBuilder: (context, i) {
              final m = rows[i];
              final down = (m['status'] ?? '') == 'down';
              return Card(
                child: ListTile(
                  leading: Icon(Icons.precision_manufacturing_outlined, color: down ? GhazlTheme.danger : GhazlTheme.navy),
                  title: Text((m['name'] ?? '').toString(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    '${machineTypeAr[(m['machine_type'] ?? '').toString()] ?? ''}'
                    '${(m['department'] ?? '').toString().isNotEmpty ? ' · ${m['department']}' : ''}'
                    '${m['next_due'] != null ? ' · صيانة ${m['next_due']}' : ''}',
                    style: const TextStyle(fontSize: 11, color: GhazlTheme.muted),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'ملصق QR',
                        onPressed: () => _showQr(m),
                        icon: const Icon(Icons.qr_code_2, size: 20),
                      ),
                      if (canEdit)
                        PopupMenuButton<String>(
                          onSelected: (v) {
                            if (v == 'rename') _rename(m);
                            if (v == 'delete') _delete(m);
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'rename', child: Text('تعديل الاسم')),
                            PopupMenuItem(value: 'delete', child: Text('حذف')),
                          ],
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
