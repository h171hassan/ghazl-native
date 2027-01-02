import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/session.dart';
import '../../data/models/machine.dart';
import '../../app/ui.dart';

/// قوائم الفحص: سجل الجولات لكل ماكينة، وإنشاء جولة جديدة ببنود وأوكس.
class ChecklistsScreen extends ConsumerStatefulWidget {
  const ChecklistsScreen({super.key});

  @override
  ConsumerState<ChecklistsScreen> createState() => _ChecklistsScreenState();
}

class _ChecklistsScreenState extends ConsumerState<ChecklistsScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _lists = _loadLists();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final raw = await ref.read(apiClientProvider).get('/checklists/runs');
    return ((raw is Map ? raw['runs'] : raw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _newRun() async {
    List<Machine> machines = const [];
    try {
      final raw = await ref.read(apiClientProvider).get('/machines');
      machines = ((raw is Map ? raw['machines'] : raw) as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Machine.fromJson)
          .toList();
    } catch (_) {}
    if (!mounted) return;
    if (machines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أضف ماكينة الأول')));
      return;
    }
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ChecklistDialog(machines: machines),
    );
    if (res == null) return;
    try {
      await ref.read(apiClientProvider).post('/checklists/run', body: res);
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتسجلت الجولة')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  /// قوائم الفحص المعرّفة على خطط الصيانة (تعديل/حذف البنود).
  late Future<List<Map<String, dynamic>>> _lists;

  Future<List<Map<String, dynamic>>> _loadLists() async {
    final raw = await ref.read(apiClientProvider).get('/pm/schedules');
    final rows = ((raw is Map ? raw['schedules'] : raw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    return rows.where((r) => (r['checklist'] ?? '').toString().trim().isNotEmpty).toList();
  }

  List<String> _items(dynamic v) {
    if (v == null) return const <String>[];
    if (v is List) {
      return v
          .map((e) => e is Map ? (e['t'] ?? e['title'] ?? e.toString()).toString() : e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList();
    }
    return v
        .toString()
        .split(RegExp(r'[\n,;]+'))
        .map((e) => e.replaceAll(RegExp(r'^[-•\s]+'), '').trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  Future<void> _editList(Map<String, dynamic> row) async {
    final id = (row['id'] ?? '').toString();
    final title = (row['title'] ?? 'قائمة فحص').toString();
    final c = TextEditingController(text: _items(row['checklist']).join('\n'));
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تعديل: $title'),
        content: TextField(
          controller: c,
          maxLines: 8,
          decoration: const InputDecoration(labelText: 'بند في كل سطر', alignLabelWithHint: true),
        ),
        actions: [
          TextButton(onPressed: () => closeDialog(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => closeDialog(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (saved != true) {
      c.dispose();
      return;
    }
    final items = c.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    c.dispose();
    await _sendUpdate(id, items, 'اتعدلت القائمة');
  }

  Future<void> _deleteList(Map<String, dynamic> row) async {
    final id = (row['id'] ?? '').toString();
    final title = (row['title'] ?? 'قائمة فحص').toString();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف قائمة الفحص'),
        content: Text('هتتحذف بنود قائمة «$title». متأكد؟'),
        actions: [
          TextButton(onPressed: () => closeDialog(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: GhazlTheme.danger),
            onPressed: () => closeDialog(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _sendUpdate(id, const <String>[], 'اتحذفت القائمة');
  }

  Future<void> _sendUpdate(String id, List<String> items, String okMsg) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(apiClientProvider).post('/pm/schedules/update', body: {
        'id': id,
        'checklist': items,
      });
      if (!mounted) return;
      setState(() => _lists = _loadLists());
      messenger.showSnackBar(SnackBar(content: Text(okMsg)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذّر الحفظ: $e')));
    }
  }

  Widget _listsTab() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _lists,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('${snap.error}', textAlign: TextAlign.center, style: const TextStyle(color: GhazlTheme.danger)),
            ),
          );
        }
        final rows = snap.data ?? const <Map<String, dynamic>>[];
        if (rows.isEmpty) return const Center(child: Text('مفيش قوائم فحص معرّفة'));
        return RefreshIndicator(
          onRefresh: () async => setState(() => _lists = _loadLists()),
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            itemCount: rows.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final r = rows[i];
              final items = _items(r['checklist']);
              return Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.checklist_rtl, color: GhazlTheme.navy),
                  title: Text('${r['title'] ?? 'قائمة فحص'}',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  subtitle: Text('${r['machine_name'] ?? ''} · ${items.length} بند',
                      style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'تعديل القائمة',
                        icon: const Icon(Icons.edit_outlined, size: 19),
                        onPressed: () => _editList(r),
                      ),
                      IconButton(
                        tooltip: 'حذف القائمة',
                        icon: const Icon(Icons.delete_outline, size: 19, color: GhazlTheme.danger),
                        onPressed: () => _deleteList(r),
                      ),
                    ],
                  ),
                  children: [
                    for (final it in items)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.circle, size: 8, color: GhazlTheme.muted),
                        title: Text(it, style: const TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('قوائم الفحص'),
          bottom: const TabBar(tabs: [Tab(text: 'القوائم'), Tab(text: 'الجولات')]),
        ),
        backgroundColor: GhazlTheme.bg,
        body: TabBarView(children: [_listsTab(), _runsTab()]),
      ),
    );
  }

  Widget _runsTab() {
    return Scaffold(
      backgroundColor: GhazlTheme.bg,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newRun,
        backgroundColor: GhazlTheme.navy,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.playlist_add_check),
        label: const Text('جولة جديدة'),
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
          final runs = snap.data ?? const <Map<String, dynamic>>[];
          if (runs.isEmpty) return const Center(child: Text('مفيش جولات فحص'));
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
              itemCount: runs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final r = runs[i];
                final ok = (r['ok_n'] ?? 0).toString();
                final total = (r['total_n'] ?? 0).toString();
                final items = (r['items'] as List? ?? const []);
                final allOk = ok == total;
                return Card(
                  child: ExpansionTile(
                    leading: Icon(
                      allOk ? Icons.verified_outlined : Icons.error_outline,
                      color: allOk ? Colors.green.shade700 : GhazlTheme.danger,
                    ),
                    title: Text('${r['machine_name'] ?? ''} — ${r['title'] ?? 'جولة فحص'}',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    subtitle: Text('${r['done_date'] ?? ''} · $ok/$total بند سليم',
                        style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                    children: [
                      for (final it in items.whereType<Map<String, dynamic>>())
                        ListTile(
                          dense: true,
                          leading: Icon(
                            it['ok'] == true ? Icons.check_circle_outline : Icons.radio_button_unchecked,
                            size: 18,
                            color: it['ok'] == true ? Colors.green.shade700 : GhazlTheme.muted,
                          ),
                          title: Text('${it['t'] ?? ''}', style: const TextStyle(fontSize: 12)),
                        ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _ChecklistDialog extends StatefulWidget {
  const _ChecklistDialog({required this.machines});
  final List<Machine> machines;

  @override
  State<_ChecklistDialog> createState() => _ChecklistDialogState();
}

class _ChecklistDialogState extends State<_ChecklistDialog> {
  final _title = TextEditingController(text: 'فحص دوري');
  final _item = TextEditingController();
  final List<({String text, bool ok})> _items = [];
  late String _machineId = widget.machines.first.id;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _item.dispose();
    super.dispose();
  }

  void _addItem() {
    final t = _item.text.trim();
    if (t.isEmpty) return;
    setState(() {
      _items.add((text: t, ok: true));
      _item.clear();
    });
  }

  void _save() {
    if (_items.isEmpty) {
      setState(() => _error = 'أضف بند واحد على الأقل');
      return;
    }
    closeDialog(context, {
      'machine_id': _machineId,
      'title': _title.text.trim().isEmpty ? 'فحص دوري' : _title.text.trim(),
      'items': [for (final i in _items) {'t': i.text, 'ok': i.ok}],
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('جولة فحص'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButton<String>(
                value: _machineId,
                isExpanded: true,
                items: [for (final m in widget.machines) DropdownMenuItem(value: m.id, child: Text(m.name))],
                onChanged: (v) => setState(() => _machineId = v ?? _machineId),
              ),
              const SizedBox(height: 8),
              TextField(controller: _title, decoration: const InputDecoration(labelText: 'عنوان الجولة')),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _item,
                      onSubmitted: (_) => _addItem(),
                      decoration: const InputDecoration(labelText: 'بند جديد'),
                    ),
                  ),
                  IconButton(onPressed: _addItem, icon: const Icon(Icons.add_circle, color: GhazlTheme.navy)),
                ],
              ),
              const SizedBox(height: 6),
              for (var i = 0; i < _items.length; i++)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _items[i].ok,
                  title: Text(_items[i].text, style: const TextStyle(fontSize: 12)),
                  onChanged: (v) => setState(() => _items[i] = (text: _items[i].text, ok: v ?? false)),
                ),
              if (_error != null) Text(_error!, style: const TextStyle(color: GhazlTheme.danger, fontSize: 12)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => closeDialog(context), child: const Text('إلغاء')),
        FilledButton(onPressed: _save, child: const Text('حفظ')),
      ],
    );
  }
}
