import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/calc_api.dart';
import '../../data/spec/specs.dart';

/// الحاسبات — نفس حاسبات الموقع القديم: المعادلات (19)، محول الوحدات (3 أنواع)،
/// حاسبة الجودة (9 اختبارات)، حاسبة الصيانة (6 أنماط). كل رقم بيتحسب على السيرفر.
class CalcHubScreen extends StatefulWidget {
  const CalcHubScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<CalcHubScreen> createState() => _CalcHubScreenState();
}

class _CalcHubScreenState extends State<CalcHubScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs =
      TabController(length: 4, vsync: this, initialIndex: widget.initialTab.clamp(0, 3));

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الحاسبات')),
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
                Tab(text: 'المعادلات'),
                Tab(text: 'محول الوحدات'),
                Tab(text: 'حاسبة الجودة'),
                Tab(text: 'حاسبة الصيانة'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: const [_EquationsTab(), _ConverterTab(), _QualityCalcTab(), _MaintCalcTab()],
            ),
          ),
        ],
      ),
    );
  }
}

/* ================= المعادلات ================= */
class _EquationsTab extends ConsumerStatefulWidget {
  const _EquationsTab();
  @override
  ConsumerState<_EquationsTab> createState() => _EquationsTabState();
}

class _EquationsTabState extends ConsumerState<_EquationsTab> {
  late final Map<String, dynamic> _seed = jsonDecode(kSeedFormulasJson) as Map<String, dynamic>;
  late final List<Map<String, dynamic>> _sections =
      (_seed['sections'] as List).cast<Map<String, dynamic>>();
  late final List<Map<String, dynamic>> _formulas =
      (_seed['formulas'] as List).cast<Map<String, dynamic>>();

  @override
  Widget build(BuildContext context) {
    final ordered = [..._sections]..sort((a, b) => (a['order'] ?? '').toString().compareTo((b['order'] ?? '').toString()));
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final s in ordered) ...[
          SectionTitle(s['name'].toString()),
          for (final f in _formulas.where((f) => f['section'] == s['path']))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _FormulaCard(formula: f),
            ),
        ],
        const SizedBox(height: 20),
      ],
    );
  }
}

class _FormulaCard extends ConsumerStatefulWidget {
  const _FormulaCard({required this.formula});
  final Map<String, dynamic> formula;

  @override
  ConsumerState<_FormulaCard> createState() => _FormulaCardState();
}

class _FormulaCardState extends ConsumerState<_FormulaCard> {
  late final List<Map<String, dynamic>> _inputs =
      (widget.formula['inputs'] as List).cast<Map<String, dynamic>>();
  late final List<TextEditingController> _c =
      List.generate(_inputs.length, (_) => TextEditingController());
  String? _out;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _c) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run() async {
    final vals = <num>[];
    for (final c in _c) {
      final n = num.tryParse(c.text.trim());
      if (n == null) {
        setState(() => _error = 'املأ كل المدخلات بأرقام صحيحة');
        return;
      }
      vals.add(n);
    }
    setState(() {
      _busy = true;
      _error = null;
      _out = null;
    });
    try {
      final r = await ref
          .read(calcApiProvider)
          .run('seedf', {'k': widget.formula['k'], 'a': vals});
      if (!mounted) return;
      final v = r['out'];
      setState(() => _out = v == null ? null : fmtNum(v));
      if (v == null) setState(() => _error = 'تعذر الحساب — راجع المدخلات');
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر الحساب — راجع المدخلات');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final outs = (widget.formula['outputs'] as List).cast<Map<String, dynamic>>();
    final o = outs.isEmpty ? <String, dynamic>{} : outs.first;
    return GhazlCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.formula['name'].toString(),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          if ((widget.formula['desc'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(widget.formula['desc'].toString(),
                style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted, height: 1.4)),
          ],
          const SizedBox(height: 8),
          for (var i = 0; i < _inputs.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: _c[i],
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: '${_inputs[i]['label']}'
                      '${(_inputs[i]['unit'] ?? '') == '' ? '' : ' (${_inputs[i]['unit']})'}',
                ),
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _busy ? null : _run,
              child: _busy
                  ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('احسب'),
            ),
          ),
          if (_out != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ResultRow(
                label: 'النتيجة: ${o['label'] ?? ''}',
                value: _out!,
                unit: (o['unit'] ?? '').toString(),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
            ),
        ],
      ),
    );
  }
}

/* ================= محول الوحدات ================= */
class _ConverterTab extends ConsumerStatefulWidget {
  const _ConverterTab();
  @override
  ConsumerState<_ConverterTab> createState() => _ConverterTabState();
}

class _ConverterTabState extends ConsumerState<_ConverterTab> {
  static const _kinds = [('count', 'نمر الغزل'), ('length', 'الطول'), ('weight', 'الوزن')];
  static const _units = {
    'count': [('Ne', 'نمرة إنجليزية (Ne)'), ('Nm', 'نمرة متري (Nm)'), ('tex', 'تكس (tex)'), ('dtex', 'ديسيتكس (dtex)'), ('den', 'دينيه (den)'), ('ktex', 'كيلوتكس (ktex)')],
    'length': [('m', 'متر (م)'), ('cm', 'سنتيمتر (سم)'), ('mm', 'مليمتر (مم)'), ('yd', 'ياردة'), ('in', 'بوصة'), ('ft', 'قدم'), ('km', 'كيلومتر')],
    'weight': [('kg', 'كيلوجرام (كجم)'), ('g', 'جرام (جم)'), ('mg', 'ملليجرام (مجم)'), ('t', 'طن'), ('lb', 'رطل (lb)'), ('oz', 'أونصة (oz)'), ('gr', 'جرين')],
  };

  String _kind = 'count';
  String _from = 'Ne';
  final _v = TextEditingController();
  List<dynamic>? _values;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _v.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final v = num.tryParse(_v.text.trim());
    if (v == null || v <= 0) {
      setState(() => _error = 'اكتب قيمة أكبر من صفر');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _values = null;
    });
    try {
      final r = await ref.read(calcApiProvider).run('conv', {'kind': _kind, 'v': v, 'from': _from});
      if (!mounted) return;
      setState(() => _values = (r['values'] as List?) ?? const []);
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذّر الحساب — راجع المدخلات أو الاتصال');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final units = _units[_kind]!;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final k in _kinds)
              ChoiceChip(
                selected: _kind == k.$1,
                label: Text(k.$2, style: const TextStyle(fontSize: 12.5)),
                onSelected: (_) => setState(() {
                  _kind = k.$1;
                  _from = _units[_kind]!.first.$1;
                  _values = null;
                  _error = null;
                }),
              ),
          ],
        ),
        const SizedBox(height: 10),
        GhazlCard(
          child: Column(
            children: [
              TextField(
                controller: _v,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'القيمة'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _from,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'من وحدة'),
                items: [
                  for (final u in units)
                    DropdownMenuItem(value: u.$1, child: Text(u.$2, style: const TextStyle(fontSize: 13))),
                ],
                onChanged: (v) => setState(() => _from = v ?? _from),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _busy ? null : _run,
                  child: _busy
                      ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('احسب'),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                ),
            ],
          ),
        ),
        if (_values != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: GhazlCard(
              child: Column(
                children: [
                  for (var i = 0; i < _values!.length && i < units.length; i++)
                    ResultRow(label: units[i].$2, value: fmtNum(_values![i])),
                ],
              ),
            ),
          ),
        if (_kind == 'count')
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: GhazlCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('جدول تحويل سريع للنمر الشائعة',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  _QuickTable(),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _QuickTable extends StatelessWidget {
  // Ne → tex = 590.54 / Ne، والباقي تحويلات مباشرة (نفس ثوابت السيرفر).
  static const _nes = [10, 16, 20, 24, 30, 36, 40, 50, 60, 80];
  @override
  Widget build(BuildContext context) {
    return Table(
      border: TableBorder.all(color: GhazlTheme.line),
      children: [
        TableRow(
          decoration: BoxDecoration(color: GhazlTheme.navy.withValues(alpha: 0.06)),
          children: const [
            _Cell('Ne', head: true),
            _Cell('Nm', head: true),
            _Cell('tex', head: true),
            _Cell('dtex', head: true),
            _Cell('denier', head: true),
          ],
        ),
        for (final ne in _nes)
          TableRow(children: [
            _Cell('$ne'),
            _Cell((ne / 1.693).toStringAsFixed(1)),
            _Cell((590.54 / ne).toStringAsFixed(1)),
            _Cell((590.54 / ne * 10).toStringAsFixed(1)),
            _Cell((590.54 / ne * 9).toStringAsFixed(1)),
          ]),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.text, {this.head = false});
  final String text;
  final bool head;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Text(text,
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: TextStyle(fontSize: 11.5, fontWeight: head ? FontWeight.w800 : FontWeight.w500)),
      );
}

/* ================= حاسبة الجودة ================= */
class _QualityCalcTab extends ConsumerStatefulWidget {
  const _QualityCalcTab();
  @override
  ConsumerState<_QualityCalcTab> createState() => _QualityCalcTabState();
}

class _QualityCalcTabState extends ConsumerState<_QualityCalcTab> {
  late final List<Map<String, dynamic>> _tests =
      (jsonDecode(kQcTestsJson) as List).cast<Map<String, dynamic>>();
  int _i = 1; // افتراضيًا اختبار النمرة (نفس ترتيب الموقع)
  SpecFormController? _form;
  Map<String, dynamic>? _r;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    _form?.dispose();
    _form = SpecFormController((_tests[_i]['fields'] as List).cast<Map<String, dynamic>>());
    _r = null;
    _error = null;
  }

  @override
  void dispose() {
    _form?.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    setState(() {
      _busy = true;
      _error = null;
      _r = null;
    });
    try {
      final r = await ref.read(calcApiProvider).run('qc', {
        'qid': _tests[_i]['id'],
        'lang': 'ar',
        ..._form!.values(numericSelects: true),
      });
      if (!mounted) return;
      setState(() => _r = r);
    } catch (_) {
      if (mounted) setState(() => _error = 'راجع المدخلات — تعذّر الحساب');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _tests[_i];
    final tiles = (_r?['tiles'] as List?)?.cast<List>() ?? const [];
    final notes = (_r?['notes'] as List?) ?? const [];
    final tables = (_r?['tables'] as List?) ?? const [];
    final plan = _r?['plan'] as Map?;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _tests.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) => ChoiceChip(
              selected: i == _i,
              label: Text('${_tests[i]['ic']} ${_tests[i]['n']}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              onSelected: (_) => setState(() {
                _i = i;
                _reset();
              }),
            ),
          ),
        ),
        const SizedBox(height: 10),
        GhazlCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t['n'].toString(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text(t['d'].toString(),
                  style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted, height: 1.45)),
              const Divider(height: 18),
              _form!.buildFields(context),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _busy ? null : _run,
                  child: _busy
                      ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('احسب'),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                ),
            ],
          ),
        ),
        if (tiles.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: GhazlCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('النتيجة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  for (final x in tiles)
                    ResultRow(
                      label: x.isNotEmpty ? x[0].toString() : '',
                      value: fmtNum(x.length > 1 ? x[1] : null),
                      unit: x.length > 2 ? x[2].toString() : '',
                    ),
                ],
              ),
            ),
          ),
        if (notes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: GhazlCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final n in notes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(n.toString(),
                          style: const TextStyle(fontSize: 11.5, height: 1.5, color: GhazlTheme.muted)),
                    ),
                ],
              ),
            ),
          ),
        if (plan != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _MiniTable(title: plan['title']?.toString() ?? 'عدد العينات', head: plan['head'] as List?, rows: plan['rows'] as List?),
          ),
        for (final tb in tables)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _MiniTable(
              title: (tb as Map)['title']?.toString() ?? '',
              head: tb['head'] as List?,
              rows: tb['rows'] as List?,
            ),
          ),
        if ((t['eq'] as List).isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: GhazlCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('المعادلات', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  for (final e in (t['eq'] as List))
                    Text('• $e',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                  if ((t['src'] as List).isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Text('المصادر', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                    for (final s in (t['src'] as List))
                      Text('• $s',
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(fontSize: 10.5, color: GhazlTheme.muted)),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 20),
      ],
    );
  }
}

class _MiniTable extends StatelessWidget {
  const _MiniTable({required this.title, this.head, this.rows});
  final String title;
  final List? head;
  final List? rows;
  @override
  Widget build(BuildContext context) {
    if (rows == null || rows!.isEmpty) return const SizedBox.shrink();
    return GhazlCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Table(
              border: TableBorder.all(color: GhazlTheme.line),
              children: [
                if (head != null)
                  TableRow(
                    decoration: BoxDecoration(color: GhazlTheme.navy.withValues(alpha: 0.06)),
                    children: [for (final h in head!) _Cell(h.toString(), head: true)],
                  ),
                for (final r in rows!)
                  TableRow(children: [for (final c in (r as List)) _Cell(c.toString())]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/* ================= حاسبة الصيانة ================= */
class _MaintCalcTab extends ConsumerStatefulWidget {
  const _MaintCalcTab();
  @override
  ConsumerState<_MaintCalcTab> createState() => _MaintCalcTabState();
}

class _MaintCalcTabState extends ConsumerState<_MaintCalcTab> {
  late final List<Map<String, dynamic>> _modes =
      (jsonDecode(kMcModesJson) as List).cast<Map<String, dynamic>>();
  int _i = 0;
  SpecFormController? _form;
  List? _rows;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    _form?.dispose();
    _form = SpecFormController((_modes[_i]['fields'] as List).cast<Map<String, dynamic>>());
    _rows = null;
    _error = null;
  }

  @override
  void dispose() {
    _form?.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    setState(() {
      _busy = true;
      _error = null;
      _rows = null;
    });
    try {
      final r = await ref.read(calcApiProvider).run('mc', {
        'mode': _modes[_i]['id'],
        'lang': 'ar',
        ..._form!.values(numericSelects: true),
      });
      if (!mounted) return;
      if (r['ok'] == false) {
        setState(() => _error = 'تحقق من القيم المدخلة (أرقام موجبة وفي حدودها المنطقية)');
      } else {
        setState(() => _rows = (r['rows'] as List?) ?? const []);
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذّر الحساب أو انتهت الجلسة');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = _modes[_i];
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _modes.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) => ChoiceChip(
              selected: i == _i,
              label: Text(_modes[i]['name'].toString(),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              onSelected: (_) => setState(() {
                _i = i;
                _reset();
              }),
            ),
          ),
        ),
        const SizedBox(height: 10),
        GhazlCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(m['name'].toString(), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
              const Divider(height: 18),
              _form!.buildFields(context),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _busy ? null : _run,
                  child: _busy
                      ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('احسب'),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                ),
            ],
          ),
        ),
        if (_rows != null && _rows!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: GhazlCard(
              child: Column(
                children: [
                  for (final r in _rows!)
                    ResultRow(
                      label: (r as List)[0].toString(),
                      value: fmtNum(r[1]),
                      unit: r.length > 2 ? r[2].toString() : '',
                    ),
                ],
              ),
            ),
          ),
        if ((m['units'] ?? '').toString().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('تعريف الوحدات: ${m['units']}',
                style: const TextStyle(fontSize: 11, color: GhazlTheme.muted, height: 1.5)),
          ),
        const SizedBox(height: 20),
      ],
    );
  }
}
