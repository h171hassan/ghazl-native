import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/calc_api.dart';

/// أدوات معمل الجودة: مقاومة الخيط المفرد، البرم، اختبار النمرة (بالوزن)، والنمرة ktex.
/// نفس أدوات الموقع القديم، وكل رقم بيتحسب على السيرفر (/calc labStr و labSamples).
class LabToolsScreen extends ConsumerStatefulWidget {
  const LabToolsScreen({super.key});

  @override
  ConsumerState<LabToolsScreen> createState() => _LabToolsScreenState();
}

enum _Tool { strength, twist, countNe, countKtex }

class _LabToolsScreenState extends ConsumerState<LabToolsScreen> {
  _Tool _tool = _Tool.strength;

  final _f = TextEditingController(); // قوة القطع (جرام-قوة)
  final _ne = TextEditingController(); // النمرة الإنجليزية
  final _len = TextEditingController(); // طول العينة (متر)
  final _tw = List.generate(5, (_) => TextEditingController());
  final _twLen = List.generate(5, (_) => TextEditingController());
  final _w = List.generate(5, (_) => TextEditingController());

  Map<String, dynamic>? _r;
  List<dynamic>? _vals;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_f, _ne, _len, ..._tw, ..._twLen, ..._w]) {
      c.dispose();
    }
    super.dispose();
  }

  num? _num(TextEditingController c) {
    final v = num.tryParse(c.text.trim());
    return (v != null && v > 0) ? v : null;
  }

  Future<void> _run() async {
    setState(() {
      _busy = true;
      _error = null;
      _r = null;
      _vals = null;
    });
    final api = ref.read(calcApiProvider);
    try {
      if (_tool == _Tool.strength) {
        final f = _num(_f), ne = _num(_ne);
        if (f == null || ne == null) throw 'املأ القوة والنمرة';
        final r = await api.run('labStr', {'F': f, 'Ne': ne});
        if (mounted) setState(() => _r = r);
      } else if (_tool == _Tool.twist) {
        final a = <num>[], b = <num>[];
        for (var i = 0; i < 5; i++) {
          final t = _num(_tw[i]), l = _num(_twLen[i]);
          if (t == null || l == null) throw 'املأ البرمات والطول لكل عينة';
          a.add(t);
          b.add(l);
        }
        final r = await api.run('labSamples', {'kind': 'twist', 'a': a, 'b': b});
        if (mounted) setState(() => _vals = (r['vals'] as List?) ?? const []);
      } else {
        final len = _num(_len);
        if (len == null) throw 'اكتب طول العينة';
        final a = <num>[];
        for (final c in _w) {
          final v = _num(c);
          if (v == null) throw 'املأ أوزان العينات الخمسة';
          a.add(v);
        }
        final r = await api.run('labSamples', {
          'kind': _tool == _Tool.countKtex ? 'ktex' : 'ne',
          'L': len,
          'a': a,
        });
        if (mounted) setState(() => _vals = (r['vals'] as List?) ?? const []);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _five(List<TextEditingController> cs, String label) => Column(
        children: [
          for (var i = 0; i < 5; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: cs[i],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: '$label ${i + 1}'),
              ),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final tools = const {
      _Tool.strength: 'مقاومة الخيط',
      _Tool.twist: 'البرم',
      _Tool.countNe: 'النمرة (Ne)',
      _Tool.countKtex: 'النمرة (ktex)',
    };
    final stats = _r == null ? null : _r;
    return Scaffold(
      appBar: AppBar(title: const Text('أدوات معمل الجودة')),
      backgroundColor: GhazlTheme.bg,
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final e in tools.entries)
                ChoiceChip(
                  selected: _tool == e.key,
                  label: Text(e.value, style: const TextStyle(fontSize: 12.5)),
                  onSelected: (_) => setState(() {
                    _tool = e.key;
                    _r = null;
                    _vals = null;
                    _error = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 10),
          GhazlCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_tool == _Tool.strength) ...[
                  TextField(
                    controller: _f,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'قوة القطع (جرام-قوة)'),
                  ),
                  TextField(
                    controller: _ne,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'النمرة الإنجليزية (Ne)'),
                  ),
                ] else if (_tool == _Tool.twist)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _five(_tw, 'برمات العينة')),
                      const SizedBox(width: 10),
                      Expanded(child: _five(_twLen, 'الطول (سم)')),
                    ],
                  )
                else ...[
                  TextField(
                    controller: _len,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'طول كل عينة (متر)'),
                  ),
                  _five(_w, 'وزن العينة (جرام)'),
                ],
                const SizedBox(height: 6),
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
          if (stats != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: GhazlCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('النتيجة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    ResultRow(label: 'تكس (tex)', value: (stats['tex'] as num?)?.toStringAsFixed(3) ?? '—'),
                    ResultRow(label: 'قوة القطع (cN)', value: (stats['FcN'] as num?)?.toStringAsFixed(2) ?? '—'),
                    ResultRow(label: 'المتانة (cN/tex)', value: (stats['tenacity'] as num?)?.toStringAsFixed(3) ?? '—'),
                  ],
                ),
              ),
            ),
          if (_vals != null && _vals!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: GhazlCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('النتيجة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    for (var i = 0; i < _vals!.length; i++)
                      ResultRow(
                        label: 'عينة ${i + 1}',
                        value: (_vals![i] as num?)?.toStringAsFixed(2) ?? '—',
                        unit: _tool == _Tool.twist ? 'TPM' : (_tool == _Tool.countKtex ? 'ktex' : 'Ne'),
                      ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 10),
          const Text(
            'المعادلات: tex = 590.541 / Ne (ASTM D2260) · المتانة = قوة القطع (cN) ÷ tex (BISFA) · '
            'CV% = الانحراف المعياري ÷ المتوسط × 100. الحساب على السيرفر بنفس دوال الموقع.',
            style: TextStyle(fontSize: 11, color: GhazlTheme.muted, height: 1.5),
          ),
        ],
      ),
    );
  }
}
