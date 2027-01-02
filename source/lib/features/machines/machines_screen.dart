import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/api_cache.dart';
import '../../core/natural_sort.dart';
import '../../core/session.dart';
import '../../data/models/machine.dart';
import '../../app/ui.dart';

/// قائمة الماكينات الحقيقية: بحث بالاسم، فلتر النوع، فلتر الحالة، وإضافة ماكينة.
class MachinesScreen extends ConsumerStatefulWidget {
  const MachinesScreen({super.key, this.initialStatus = ''});

  /// فلتر الحالة الابتدائي — بييجي من كارت الرئيسية (مثلاً «ماكينات متوقفة»).
  final String initialStatus;

  @override
  ConsumerState<MachinesScreen> createState() => _MachinesScreenState();
}

class _MachinesScreenState extends ConsumerState<MachinesScreen> {
  static const _types = [
    ('', 'الكل'),
    ('carding', 'كرد'),
    ('drawing', 'سحب'),
    ('roving', 'تفتيح'),
    ('spinning', 'غزل'),
    ('twisting', 'برم'),
    ('winding', 'تدوير'),
    ('general', 'عام'),
  ];
  static const _statuses = [('', 'الكل'), ('running', 'شغالة'), ('down', 'متوقفة')];

  final _search = TextEditingController();
  String _type = '';
  late String _status = widget.initialStatus;
  late Future<List<Machine>> _future;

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

  bool _refreshing = false;

  Future<List<Machine>> _load() async {
    // كاش الأول: القايمة تظهر فورًا، وبعدين تحديث صامت من الشبكة.
    final cached = await ApiCache.read('machines');
    if (cached != null) {
      final parsed = _parse(cached);
      if (parsed.isNotEmpty) {
        if (!_refreshing) {
          _refreshing = true;
          Future<void>(() async {
            try {
              final j = await ref.read(apiClientProvider).get('/machines');
              await ApiCache.write('machines', j);
              if (mounted) setState(() => _future = Future.value(_parse(j)));
            } catch (_) {} finally {
              _refreshing = false;
            }
          });
        }
        return parsed;
      }
    }
    final api = ref.read(apiClientProvider);
    final j = await api.get('/machines');
    await ApiCache.write('machines', j);
    return _parse(j);
  }

  List<Machine> _parse(dynamic j) {
    final list = (j is Map ? j['machines'] : j) as List? ?? const [];
    return list.whereType<Map<String, dynamic>>().map(Machine.fromJson).toList();
  }

  void _reload() => setState(() => _future = _load());

  List<Machine> _filter(List<Machine> all) {
    final q = _search.text.trim();
    final rows = all.where((m) {
      if (_type.isNotEmpty && m.type != _type) return false;
      if (_status.isNotEmpty && m.status != _status) return false;
      if (q.isNotEmpty && !m.name.contains(q)) return false;
      return true;
    }).toList();
    // ترتيب طبيعي: 1C ثم 2C ثم 10C (مش ترتيب نصي)، وبنفس ترتيب النوع ثم الرقم.
    rows.sort((a, b) {
      final t = a.type.compareTo(b.type);
      if (t != 0) return t;
      return compareMachineNames(a.name, b.name);
    });
    return rows;
  }

  Future<void> _addMachine() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _MachineFormDialog(),
    );
    if (result == null) return;
    try {
      await ref.read(apiClientProvider).post('/machines', body: result);
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت إضافة الماكينة')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    final canEdit = me?.canMaintain ?? false;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('الماكينات'), actions: [
        IconButton(onPressed: () => context.push('/machines/admin'), icon: const Icon(Icons.tune), tooltip: 'إدارة الماكينات'),
      ]),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: _addMachine,
              backgroundColor: GhazlTheme.navy,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('ماكينة'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'ابحث باسم الماكينة',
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
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final t in _types)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: ChoiceChip(
                      label: Text(t.$2, style: const TextStyle(fontSize: 12)),
                      selected: _type == t.$1,
                      onSelected: (_) => setState(() => _type = t.$1),
                    ),
                  ),
                const SizedBox(width: 8),
                for (final s in _statuses)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: ChoiceChip(
                      label: Text(s.$2, style: const TextStyle(fontSize: 12)),
                      selected: _status == s.$1,
                      onSelected: (_) => setState(() => _status = s.$1),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Machine>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return _ErrorBox(message: '${snap.error}', onRetry: _reload);
                }
                final machines = _filter(snap.data ?? const []);
                if (machines.isEmpty) {
                  return const Center(child: Text('مفيش ماكينات مطابقة'));
                }
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                    itemCount: machines.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final m = machines[i];
                      final down = m.status == 'down';
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: (down ? GhazlTheme.danger : GhazlTheme.navy).withValues(alpha: 0.12),
                            child: Icon(
                              down ? Icons.pause_circle_outline : Icons.play_circle_outline,
                              color: down ? GhazlTheme.danger : GhazlTheme.navy,
                            ),
                          ),
                          title: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              '${m.typeLabel} · ${down ? 'متوقفة' : 'شغالة'}'
                              '${(m.count ?? '').trim().isEmpty ? '' : ' · نمرة ${(m.count ?? '').replaceAll('.0', '')}${(m.unit ?? '').trim().isEmpty ? '' : ' ${m.unit}'}'}'
                              '${m.pmIntervalDays != null ? ' · وقائية كل ${m.pmIntervalDays} يوم' : ''}',
                              style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted),
                            ),
                          ),
                          trailing: const Icon(Icons.chevron_left, size: 18),
                          onTap: () => context.push('/machines/${m.id}'),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, color: GhazlTheme.danger),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: GhazlTheme.danger)),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: onRetry, child: const Text('جرّب تاني')),
          ],
        ),
      ),
    );
  }
}

class _MachineFormDialog extends StatefulWidget {
  const _MachineFormDialog();

  @override
  State<_MachineFormDialog> createState() => _MachineFormDialogState();
}

class _MachineFormDialogState extends State<_MachineFormDialog> {
  static const _types = [
    ('carding', 'كرد'),
    ('drawing', 'سحب'),
    ('roving', 'تفتيح'),
    ('spinning', 'غزل'),
    ('twisting', 'برم'),
    ('winding', 'تدوير'),
    ('general', 'عام'),
  ];

  final _name = TextEditingController();
  final _pm = TextEditingController();
  final _dept = TextEditingController();
  String _type = 'general';
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _pm.dispose();
    _dept.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'اكتب اسم الماكينة');
      return;
    }
    closeDialog(context, {
      'name': name,
      'machine_type': _type,
      if (_pm.text.trim().isNotEmpty) 'pm_interval_days': int.tryParse(_pm.text.trim()),
      if (_dept.text.trim().isNotEmpty) 'department': _dept.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('ماكينة جديدة'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'الاسم'),
            ),
            const SizedBox(height: 8),
            DropdownButton<String>(
              value: _type,
              isExpanded: true,
              items: [for (final t in _types) DropdownMenuItem(value: t.$1, child: Text(t.$2))],
              onChanged: (v) => setState(() => _type = v ?? 'general'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _pm,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'دورة الصيانة الوقائية (يوم)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _dept,
              decoration: const InputDecoration(labelText: 'القسم (اختياري)'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: GhazlTheme.danger, fontSize: 12)),
            ],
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
