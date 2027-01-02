import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/calc_api.dart';
import '../../data/spec/specs.dart';

/// حاسبة إنتاج الغزل — 7 أنماط بنفس حقول الموقع القديم بالحرف،
/// والحساب بيتعمل على السيرفر (/api/v2/calc) فالأرقام مطابقة للموقع.
class ProdCalcScreen extends ConsumerStatefulWidget {
  const ProdCalcScreen({super.key});

  @override
  ConsumerState<ProdCalcScreen> createState() => _ProdCalcScreenState();
}

class _ProdCalcScreenState extends ConsumerState<ProdCalcScreen> {
  late final List<Map<String, dynamic>> _modes =
      (jsonDecode(kCalcModesJson) as List).cast<Map<String, dynamic>>();
  int _i = 0;
  SpecFormController? _form;
  Map<String, dynamic>? _result;
  String? _error;
  bool _busy = false;

  Map<String, dynamic> get _mode => _modes[_i];

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    _form?.dispose();
    _form = SpecFormController((_mode['fields'] as List).cast<Map<String, dynamic>>());
    _result = null;
    _error = null;
  }

  @override
  void dispose() {
    _form?.dispose();
    super.dispose();
  }

  Future<void> _calc() async {
    final form = _form!;
    final miss = form.missing();
    if (miss.isNotEmpty) {
      setState(() => _error = 'املأ: ${miss.join('، ')}');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    try {
      final r = await ref.read(calcApiProvider).run(_mode['id'].toString(), form.values());
      if (!mounted) return;
      setState(() => _result = r);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'تعذّر الحساب — راجع المدخلات أو الاتصال');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final outputs = (_mode['outputs'] as List).cast<Map<String, dynamic>>();
    return Scaffold(
      appBar: AppBar(title: const Text('حاسبة إنتاج الغزل')),
      backgroundColor: GhazlTheme.bg,
      body: ListView(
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
                label: Text('${_modes[i]['icon']} ${_modes[i]['name']}',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                onSelected: (_) => setState(() {
                  _i = i;
                  _reset();
                }),
              ),
            ),
          ),
          const SizedBox(height: 12),
          GhazlCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_mode['name'].toString(),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(_mode['desc'].toString(),
                    style: const TextStyle(fontSize: 12, color: GhazlTheme.muted, height: 1.5)),
                const Divider(height: 20),
                _form!.buildFields(context),
                const SizedBox(height: 4),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _busy ? null : _calc,
                    child: _busy
                        ? const SizedBox(
                            height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('احسب'),
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error!,
                        style: const TextStyle(color: Colors.red, fontSize: 12.5)),
                  ),
              ],
            ),
          ),
          if (_result != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: GhazlCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('النتيجة',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    for (final o in outputs)
                      if (_result![o['key']] != null)
                        ResultRow(
                          label: o['label'].toString(),
                          value: fmtNum(_result![o['key']]),
                          unit: (o['unit'] ?? '').toString(),
                        ),
                    const Divider(height: 18),
                    Text('المعادلة: ${_mode['formula']}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                    if ((_mode['sources'] as List).isNotEmpty) ...[
                      const SizedBox(height: 6),
                      for (final s in (_mode['sources'] as List))
                        Text('• $s',
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontSize: 10.5, color: GhazlTheme.muted)),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
