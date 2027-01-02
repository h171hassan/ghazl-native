import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';
import 'defect_check_screen.dart' show machineTypes;

/// مرجع العيوب: قائمة النطاقات (الطول الموجي) بأسبابها وحلولها، مع إضافة وحذف.
class DefectRefsScreen extends ConsumerStatefulWidget {
  const DefectRefsScreen({super.key});

  @override
  ConsumerState<DefectRefsScreen> createState() => _DefectRefsScreenState();
}

class _DefectRefsScreenState extends ConsumerState<DefectRefsScreen> {
  late Future<List<Map<String, dynamic>>> _future;
  final _search = TextEditingController();
  bool _busy = false;
  String _machine = '';

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// مرجع العيوب: `/refs?full=1` (base + company) ولو المسار مش راجع
  /// بنقرا النسخة المكتوبة جوه التطبيق (assets/defect_refs.json) فما تفضلش فاضية.
  Future<List<Map<String, dynamic>>> _load() async {
    final api = ref.read(apiClientProvider);
    try {
      final raw = await api.get('/refs', query: {'full': 1});
      final list = raw is Map ? (raw['defects'] ?? raw['rows']) : raw;
      final parsed = (list as List? ?? const []).whereType<Map<String, dynamic>>().map(_norm).toList();
      if (parsed.isNotEmpty) return parsed;
    } catch (_) {}
    try {
      final txt = await rootBundle.loadString('assets/defect_refs.json');
      final list = jsonDecode(txt);
      return (list as List? ?? const []).whereType<Map<String, dynamic>>().map(_norm).toList();
    } catch (_) {
      return const <Map<String, dynamic>>[];
    }
  }

  /// توحيد أسماء الحقول بين مسار السيرفر والنسخة المحلية.
  static Map<String, dynamic> _norm(Map<String, dynamic> r) => {
        ...r,
        'location': r['probable_location'] ?? r['location'] ?? '',
        'min_cm': r['defect_length_min_cm'] ?? r['min_cm'] ?? '',
        'max_cm': r['defect_length_max_cm'] ?? r['max_cm'] ?? '',
        'source': r['source'] ?? 'base',
      };

  void _reload() => setState(() => _future = _load());

  Future<void> _delete(Map<String, dynamic> r) async {
    final id = (r['id'] ?? '').toString();
    if (id.isEmpty) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).delete('/refs?id=${Uri.encodeQueryComponent(id)}');
      _reload();
    } on ApiException catch (e) {
      _snack(e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String text, {bool bad = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), backgroundColor: bad ? GhazlTheme.danger : GhazlTheme.navy),
    );
  }

  Future<void> _openAdd() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _AddRefSheet(),
    );
    if (ok == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    final canEdit = me?.isManager ?? false;
    return Scaffold(
      backgroundColor: GhazlTheme.bg,
      appBar: AppBar(
        title: const Text('مرجع العيوب'),
        actions: [
          IconButton(onPressed: _busy ? null : _reload, icon: const Icon(Icons.refresh)),
          if (canEdit) IconButton(onPressed: _busy ? null : _openAdd, icon: const Icon(Icons.add)),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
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
          final all = snap.data ?? const <Map<String, dynamic>>[];
          final q = _search.text.trim();
          var rows = _machine.isEmpty ? all : all.where((r) => r['machine_type'] == _machine).toList();
          if (q.isNotEmpty) {
            rows = rows
                .where((r) => '${r['location']} ${r['cause']} ${r['solution']} ${r['notes']}'.contains(q))
                .toList();
          }
          final machines = <String>{for (final r in all) (r['machine_type'] ?? '').toString()}
            .where((m) => m.isNotEmpty)
            .toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search, size: 20),
                    hintText: 'ابحث في السبب أو المكان أو الحل…',
                  ),
                ),
              ),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    ChoiceChip(
                      label: const Text('الكل', style: TextStyle(fontSize: 11.5)),
                      selected: _machine.isEmpty,
                      onSelected: (_) => setState(() => _machine = ''),
                    ),
                    for (final m in machines) ...[
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: Text(machineTypes[m] ?? m, style: const TextStyle(fontSize: 11.5)),
                        selected: _machine == m,
                        onSelected: (_) => setState(() => _machine = m),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: rows.isEmpty
                    ? const Center(child: Text('مفيش نتائج'))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        itemCount: rows.length,
                        itemBuilder: (context, i) {
                          final r = rows[i];
                          final mt = (r['machine_type'] ?? '').toString();
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: GhazlTheme.navy2.withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          '${machineTypes[mt] ?? mt} · ${r['min_cm']}–${r['max_cm']} سم',
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: (r['source'] == 'company'
                                                  ? const Color(0xFF15803D)
                                                  : GhazlTheme.muted)
                                              .withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          r['source'] == 'company' ? 'خاص بالشركة' : 'مرجع عام',
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                            color: r['source'] == 'company'
                                                ? const Color(0xFF15803D)
                                                : GhazlTheme.muted,
                                          ),
                                        ),
                                      ),
                                      const Spacer(),
                                      if (canEdit && (r['id'] ?? '').toString().isNotEmpty)
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          onPressed: _busy ? null : () => _delete(r),
                                          icon: const Icon(Icons.delete_outline, size: 18, color: GhazlTheme.danger),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  _line('المكان المحتمل', r['location']),
                                  _line('السبب', r['cause']),
                                  _line('الحل', r['solution']),
                                  if ((r['notes'] ?? '').toString().trim().isNotEmpty)
                                    _line('ملاحظات', r['notes']),
                                ],
                              ),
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

  Widget _line(String label, dynamic value) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: RichText(
          text: TextSpan(
            style: const TextStyle(fontSize: 11.8, color: GhazlTheme.ink, height: 1.35),
            children: [
              TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w800)),
              TextSpan(text: (value ?? '').toString()),
            ],
          ),
        ),
      );
}

class _AddRefSheet extends ConsumerStatefulWidget {
  const _AddRefSheet();

  @override
  ConsumerState<_AddRefSheet> createState() => _AddRefSheetState();
}

class _AddRefSheetState extends ConsumerState<_AddRefSheet> {
  final _min = TextEditingController();
  final _max = TextEditingController();
  final _loc = TextEditingController();
  final _cause = TextEditingController();
  final _sol = TextEditingController();
  String _mt = 'spinning';
  bool _saving = false;

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    _loc.dispose();
    _cause.dispose();
    _sol.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final mn = double.tryParse(_min.text.trim());
    final mx = double.tryParse(_max.text.trim());
    if (mn == null || mx == null || mn <= 0 || mx < mn) {
      _err('ادخل نطاق صحيح (الأدنى ≤ الأقصى)');
      return;
    }
    if (_loc.text.trim().isEmpty || _cause.text.trim().isEmpty || _sol.text.trim().isEmpty) {
      _err('املأ المكان والسبب والحل');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(apiClientProvider).post('/refs', body: {
        'machine_type': _mt,
        'min': mn,
        'max': mx,
        'location': _loc.text.trim(),
        'cause': _cause.text.trim(),
        'solution': _sol.text.trim(),
      });
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      _err(e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _err(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), backgroundColor: GhazlTheme.danger));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottom),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('بند جديد في المرجع', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            DropdownButton<String>(
              value: _mt,
              isExpanded: true,
              items: machineTypes.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
              onChanged: (v) => setState(() => _mt = v ?? _mt),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: TextField(controller: _min, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'من (سم)'))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: _max, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'إلى (سم)'))),
              ],
            ),
            const SizedBox(height: 8),
            TextField(controller: _loc, decoration: const InputDecoration(labelText: 'المكان المحتمل')),
            const SizedBox(height: 8),
            TextField(controller: _cause, decoration: const InputDecoration(labelText: 'السبب')),
            const SizedBox(height: 8),
            TextField(controller: _sol, maxLines: 2, decoration: const InputDecoration(labelText: 'الحل')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('إضافة'),
            ),
          ],
        ),
      ),
    );
  }
}
