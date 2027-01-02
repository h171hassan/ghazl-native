import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// الحاسبات: تحويل نمر الغزل وحساب الإنتاج — حسابات محلية بدون سيرفر.
class CalcScreen extends StatefulWidget {
  const CalcScreen({super.key});

  @override
  State<CalcScreen> createState() => _CalcScreenState();
}

class _CalcScreenState extends State<CalcScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);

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
              labelColor: GhazlTheme.navy,
              unselectedLabelColor: GhazlTheme.muted,
              indicatorColor: GhazlTheme.navy,
              labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              tabs: const [Tab(text: 'نمر الغزل'), Tab(text: 'حساب الإنتاج')],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: const [_CountTab(), _ProductionTab()],
            ),
          ),
        ],
      ),
    );
  }
}

/// تحويل النمر: Ne (قطن) · Nm (متري) · tex · denier
class _CountTab extends StatefulWidget {
  const _CountTab();

  @override
  State<_CountTab> createState() => _CountTabState();
}

class _CountTabState extends State<_CountTab> {
  final _input = TextEditingController(text: '20');
  String _from = 'Ne';

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  double? get _value => double.tryParse(_input.text.trim());

  /// كل القيم تُحوَّل إلى tex كوحدة وسيطة.
  double? get _tex {
    final v = _value;
    if (v == null || v <= 0) return null;
    switch (_from) {
      case 'Ne':
        return 590.5 / v;
      case 'Nm':
        return 1000 / v;
      case 'denier':
        return v / 9;
      default:
        return v;
    }
  }

  String _fmt(double? v) => v == null ? '—' : (v * 1000).round() / 1000 == v ? v.toStringAsFixed(0) : v.toStringAsFixed(3);

  @override
  Widget build(BuildContext context) {
    final tex = _tex;
    final rows = <(String, double?)>[
      ('Ne (قطن)', tex == null ? null : 590.5 / tex),
      ('Nm (متري)', tex == null ? null : 1000 / tex),
      ('tex', tex),
      ('denier', tex == null ? null : tex * 9),
    ];
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(labelText: 'القيمة'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    DropdownButton<String>(
                      value: _from,
                      items: const [
                        DropdownMenuItem(value: 'Ne', child: Text('Ne')),
                        DropdownMenuItem(value: 'Nm', child: Text('Nm')),
                        DropdownMenuItem(value: 'tex', child: Text('tex')),
                        DropdownMenuItem(value: 'denier', child: Text('denier')),
                      ],
                      onChanged: (v) => setState(() => _from = v ?? 'Ne'),
                    ),
                  ],
                ),
                const Divider(height: 24),
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Expanded(child: Text(r.$1, style: const TextStyle(fontSize: 12.5))),
                        Text(_fmt(r.$2),
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: GhazlTheme.navy)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ProductionTab extends StatefulWidget {
  const _ProductionTab();

  @override
  State<_ProductionTab> createState() => _ProductionTabState();
}

class _ProductionTabState extends State<_ProductionTab> {
  final _spindles = TextEditingController(text: '1200');
  final _speed = TextEditingController(text: '15000');
  final _eff = TextEditingController(text: '92');
  final _count = TextEditingController(text: '20');

  @override
  void dispose() {
    for (final c in [_spindles, _speed, _eff, _count]) {
      c.dispose();
    }
    super.dispose();
  }

  /// الإنتاج بالكيلو في الوردية (٨ ساعات): عدد الأسبندلات × السرعة (لفة/دقيقة) × ٦٠ × ٤٨٠ × الكفاءة ÷ (عدد النمر × ٥٩٠.٥ × ١٠٠٠)
  double? get _kg {
    final sp = double.tryParse(_spindles.text.trim());
    final rpm = double.tryParse(_speed.text.trim());
    final eff = double.tryParse(_eff.text.trim());
    final ne = double.tryParse(_count.text.trim());
    if (sp == null || rpm == null || eff == null || ne == null || ne <= 0) return null;
    final tex = 590.5 / ne;
    return (sp * rpm * 60 * 8 * (eff / 100) * tex) / 1000000;
  }

  @override
  Widget build(BuildContext context) {
    final kg = _kg;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                TextField(
                  controller: _spindles,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'عدد الأسبندلات'),
                ),
                TextField(
                  controller: _speed,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'السرعة (لفة/دقيقة)'),
                ),
                TextField(
                  controller: _eff,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'الكفاءة %'),
                ),
                TextField(
                  controller: _count,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'نمر الخيط (Ne)'),
                ),
                const Divider(height: 24),
                Row(
                  children: [
                    const Expanded(child: Text('إنتاج الوردية (٨ ساعات)', style: TextStyle(fontSize: 12.5))),
                    Text(kg == null ? '—' : '${(kg).toStringAsFixed(1)} كجم',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: GhazlTheme.navy)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
