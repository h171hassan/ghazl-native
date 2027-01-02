import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/natural_sort.dart';
import '../../core/session.dart';
import '../../data/models/machine.dart';
import '../../data/models/ops.dart';
import '../../app/ui.dart';

/// الجودة: ملخص الفحوصات + سجل فحوصات المعمل + إضافة فحص.
class QualityScreen extends ConsumerStatefulWidget {
  const QualityScreen({super.key});

  @override
  ConsumerState<QualityScreen> createState() => _QualityScreenState();
}

class _QualityScreenState extends ConsumerState<QualityScreen> {
  late Future<({List<QcCheck> rows, List<QcSummary> summary})> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<({List<QcCheck> rows, List<QcSummary> summary})> _load() async {
    final raw = await ref.read(apiClientProvider).get('/qchk');
    final map = raw is Map<String, dynamic> ? raw : <String, dynamic>{};
    final rows = (map['rows'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(QcCheck.fromJson)
        .toList();
    final summary = (map['summary'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(QcSummary.fromJson)
        .toList();
    return (rows: rows, summary: summary);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _addCheck() async {
    List<Machine> machines = const [];
    try {
      final raw = await ref.read(apiClientProvider).get('/machines');
      machines = ((raw is Map ? raw['machines'] : raw) as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Machine.fromJson)
          .toList()..sort((a, b) => compareMachineNames(a.name, b.name));
    } catch (_) {}
    if (!mounted) return;
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _QcDialog(machines: machines),
    );
    if (res == null) return;
    try {
      final out = await ref.read(apiClientProvider).post('/qchk/add', body: res);
      if (!mounted) return;
      _reload();
      final result = out is Map ? out['result'] : null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result == 'fail' ? 'الفحص راسب — اتبعت تنبيه' : 'الفحص مقبول')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GhazlTheme.bg,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addCheck,
        backgroundColor: GhazlTheme.navy,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('فحص'),
      ),
      body: FutureBuilder<({List<QcCheck> rows, List<QcSummary> summary})>(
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
          final data = snap.data!;
          final fails = data.rows.where((r) => r.failed).length;
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
              children: [
                Row(
                  children: [
                    _stat('فحوصات', '${data.rows.length}', GhazlTheme.navy),
                    const SizedBox(width: 8),
                    _stat('راسبة', '$fails', GhazlTheme.danger),
                    const SizedBox(width: 8),
                    _stat('أنواع الاختبار', '${data.summary.length}', Colors.green.shade700),
                  ],
                ),
                const SizedBox(height: 14),
                if (data.summary.isNotEmpty) ...[
                  const Text('ملخص بالاختبار', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  for (final s in data.summary)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Expanded(child: Text(s.test, style: const TextStyle(fontSize: 12))),
                          Text('${s.n} فحص · راسب ${s.fail} · متوسط ${s.avg}',
                              style: TextStyle(
                                fontSize: 11,
                                color: s.fail > 0 ? GhazlTheme.danger : GhazlTheme.muted,
                              )),
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),
                ],
                const Text('آخر الفحوصات', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                if (data.rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('مفيش فحوصات مسجلة', style: TextStyle(fontSize: 12, color: GhazlTheme.muted)),
                  )
                else
                  for (final r in data.rows.take(60))
                    Card(
                      child: ListTile(
                        dense: true,
                        leading: Icon(
                          r.failed ? Icons.cancel_outlined : Icons.check_circle_outline,
                          color: r.failed ? GhazlTheme.danger : Colors.green.shade700,
                        ),
                        title: Text('${r.testName} = ${r.value}',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          '${r.checkDate}'
                          '${r.product.isNotEmpty ? ' · ${r.product}' : ''}'
                          '${r.lotNo.isNotEmpty ? ' · لوط ${r.lotNo}' : ''}'
                          '${r.machineName.isNotEmpty ? ' · ${r.machineName}' : ''}',
                          style: const TextStyle(fontSize: 11, color: GhazlTheme.muted),
                        ),
                      ),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _stat(String label, String value, Color tone) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              children: [
                Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: tone)),
                Text(label, style: const TextStyle(fontSize: 10.5, color: GhazlTheme.muted)),
              ],
            ),
          ),
        ),
      );
}

class _QcDialog extends StatefulWidget {
  const _QcDialog({required this.machines});
  final List<Machine> machines;

  @override
  State<_QcDialog> createState() => _QcDialogState();
}

class _QcDialogState extends State<_QcDialog> {
  final _test = TextEditingController();
  final _value = TextEditingController();
  final _min = TextEditingController();
  final _max = TextEditingController();
  final _product = TextEditingController();
  final _lot = TextEditingController();
  final _notes = TextEditingController();
  String? _machineId;
  String? _error;

  @override
  void dispose() {
    for (final c in [_test, _value, _min, _max, _product, _lot, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final test = _test.text.trim();
    final value = double.tryParse(_value.text.trim());
    if (test.isEmpty || value == null) {
      setState(() => _error = 'اكتب اسم الاختبار وقيمة رقمية');
      return;
    }
    closeDialog(context, {
      'test_name': test,
      'value': value,
      if (_min.text.trim().isNotEmpty) 'min_limit': double.tryParse(_min.text.trim()),
      if (_max.text.trim().isNotEmpty) 'max_limit': double.tryParse(_max.text.trim()),
      if (_product.text.trim().isNotEmpty) 'product': _product.text.trim(),
      if (_lot.text.trim().isNotEmpty) 'lot_no': _lot.text.trim(),
      if (_machineId != null) 'machine_id': _machineId,
      if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('فحص جودة'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _test, decoration: const InputDecoration(labelText: 'اسم الاختبار')),
            const SizedBox(height: 8),
            TextField(
              controller: _value,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'القيمة'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _min,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'الحد الأدنى'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _max,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'الحد الأقصى'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(controller: _product, decoration: const InputDecoration(labelText: 'الصنف')),
            const SizedBox(height: 8),
            TextField(controller: _lot, decoration: const InputDecoration(labelText: 'رقم اللوط')),
            const SizedBox(height: 8),
            if (widget.machines.isNotEmpty)
              DropdownButton<String>(
                value: _machineId,
                isExpanded: true,
                hint: const Text('الماكينة (اختياري)'),
                items: [
                  const DropdownMenuItem<String>(value: null, child: Text('بدون ماكينة')),
                  for (final m in widget.machines) DropdownMenuItem(value: m.id, child: Text(m.name)),
                ],
                onChanged: (v) => setState(() => _machineId = v),
              ),
            TextField(controller: _notes, maxLines: 2, decoration: const InputDecoration(labelText: 'ملاحظات')),
            if (_error != null) Text(_error!, style: const TextStyle(color: GhazlTheme.danger, fontSize: 12)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => closeDialog(context), child: const Text('إلغاء')),
        FilledButton(onPressed: _save, child: const Text('حفظ')),
      ],
    );
  }
}
