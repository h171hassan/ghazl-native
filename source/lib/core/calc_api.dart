import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'session.dart';

/// كل الأرقام والحسابات بتتحسب على السيرفر (نفس دالة /api/v2/calc اللي بيستخدمها
/// الموقع القديم) — فالناتج مطابق حرفيًا للموقع، ومفيش معادلة معاد كتابتها هنا.
class CalcApi {
  CalcApi(this._api);
  final ApiClient _api;

  Future<Map<String, dynamic>> run(String fn, Map<String, dynamic> input) async {
    final res = await _api.post('/calc', body: {'fn': fn, 'input': input});
    if (res is Map && res['result'] is Map) {
      return (res['result'] as Map).cast<String, dynamic>();
    }
    if (res is Map) return {'out': res['result']};
    return {'out': res};
  }
}

final calcApiProvider = Provider<CalcApi>((ref) => CalcApi(ref.read(apiClientProvider)));

/// نفس تنسيق الأرقام في الموقع: تقريب لـ3 خانات عشرية وحذف الأصفار.
String fmtNum(dynamic x) {
  if (x == null) return '—';
  final num? v = x is num ? x : num.tryParse(x.toString());
  if (v == null || !v.isFinite) return '—';
  final r = (v * 1000).round() / 1000;
  if (r == r.roundToDouble() && r.abs() < 1e15) return r.toStringAsFixed(0);
  return r.toString();
}

/// حقل واحد في نموذج محسوب من مواصفات قديمة (رقم / قائمة / اختيار).
/// أشكال الحقول مختلفة بين المواصفات: حاسبة الإنتاج بتستخدم
/// (type/label/def/opts)، وحاسبة الجودة بتستخدم (t/l/d/o) — بنوحّدهم هنا.
String _typeOf(Map<String, dynamic> f) => (f['t'] ?? f['type'] ?? 'n').toString();
String _labelOf(Map<String, dynamic> f) => (f['label'] ?? f['l'] ?? f['id'] ?? '').toString();
dynamic _defOf(Map<String, dynamic> f) => f.containsKey('def') ? f['def'] : f['d'];
String _unitOf(Map<String, dynamic> f) => (f['unit'] ?? f['u'] ?? '').toString();

List<Map<String, dynamic>> _optsOf(Map<String, dynamic> f) {
  final raw = f['opts'] ?? f['sel'] ?? f['o'];
  if (raw is! List) return const [];
  final out = <Map<String, dynamic>>[];
  for (final o in raw) {
    if (o is Map) {
      out.add({'v': (o['v'] ?? o['value']).toString(), 'label': (o['label'] ?? o['v']).toString()});
    } else if (o is List && o.length >= 2) {
      out.add({'v': o[0].toString(), 'label': o[1].toString()});
    } else {
      out.add({'v': o.toString(), 'label': o.toString()});
    }
  }
  return out;
}

bool _isSelect(Map<String, dynamic> f) => _typeOf(f) == 'sel' || _typeOf(f) == 'select' || _optsOf(f).isNotEmpty;

class SpecFormController {
  SpecFormController(this.fields) {
    for (final f in fields) {
      final id = f['id'].toString();
      if (_isSelect(f)) {
        final opts = _optsOf(f);
        final def = _defOf(f);
        sels[id] = def != null
            ? def.toString()
            : (opts.isNotEmpty ? opts.first['v'].toString() : '');
      } else {
        final def = _defOf(f);
        ctrls[id] = TextEditingController(text: (def == null) ? '' : def.toString());
      }
    }
  }

  final List<Map<String, dynamic>> fields;
  final Map<String, TextEditingController> ctrls = {};
  final Map<String, String> sels = {};

  void dispose() {
    for (final c in ctrls.values) {
      c.dispose();
    }
  }

  bool visible(Map<String, dynamic> f) {
    final cond = f['showIf'];
    if (cond is! Map) return true;
    for (final e in cond.entries) {
      if (sels[e.key] != e.value.toString()) return false;
    }
    return true;
  }

  /// القيم اللي تتبعت للسيرفر. حقل القائمة (list) بيتبعت كنص خام زي الموقع.
  Map<String, dynamic> values({String listKey = 'rr', bool numericSelects = false}) {
    final out = <String, dynamic>{};
    for (final f in fields) {
      if (!visible(f)) continue;
      final id = f['id'].toString();
      if (_typeOf(f) == 'list') {
        final t = ctrls[id]?.text.trim() ?? '';
        if (t.isNotEmpty) out[listKey] = t;
        continue;
      }
      if (_isSelect(f)) {
        final v = sels[id] ?? '';
        if (v.isEmpty) continue;
        if (numericSelects) {
          final n = num.tryParse(v);
          out[id] = n ?? v;
        } else {
          out[id] = v;
        }
        continue;
      }
      final raw = ctrls[id]?.text.trim() ?? '';
      if (raw.isEmpty) continue;
      final n = num.tryParse(raw);
      if (n == null) continue;
      out[id] = n;
    }
    return out;
  }

  List<String> missing() {
    final out = <String>[];
    for (final f in fields) {
      if (!visible(f)) continue;
      if (f['opt'] == true || _isSelect(f) || _typeOf(f) == 'list') continue;
      final id = f['id'].toString();
      final raw = ctrls[id]?.text.trim() ?? '';
      if (raw.isEmpty) out.add(_labelOf(f));
    }
    return out;
  }

  Widget buildFields(BuildContext context) {
    final widgets = <Widget>[];
    for (final f in fields) {
      if (!visible(f)) continue;
      final id = f['id'].toString();
      final label = _labelOf(f);
      final unit = _unitOf(f);
      final suffix = unit.isEmpty ? null : Text(unit, style: const TextStyle(fontSize: 12));
      if (_typeOf(f) == 'list') {
        widgets.add(Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextField(
            controller: ctrls[id],
            minLines: 2,
            maxLines: 4,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: label, hintText: f['hint']?.toString()),
          ),
        ));
        continue;
      }
      final opts = _optsOf(f);
      if (opts.isNotEmpty) {
        final items = <DropdownMenuItem<String>>[
          for (final o in opts)
            DropdownMenuItem<String>(
              value: o['v'].toString(),
              child: Text(o['label'].toString(), style: const TextStyle(fontSize: 13)),
            ),
        ];
        widgets.add(Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DropdownButtonFormField<String>(
            value: sels[id],
            isExpanded: true,
            decoration: InputDecoration(labelText: label),
            items: items,
            onChanged: (v) => sels[id] = v ?? '',
          ),
        ));
        continue;
      }
      widgets.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: ctrls[id],
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: suffix,
            hintText: f['opt'] == true ? 'اختياري' : null,
          ),
        ),
      ));
    }
    return Column(children: widgets);
  }
}

/// صف نتيجة: التسمية والقيمة والوحدة.
class ResultRow extends StatelessWidget {
  const ResultRow({super.key, required this.label, required this.value, this.unit = ''});
  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
          Text(value,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              textDirection: TextDirection.ltr),
          if (unit.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 6),
              child: Text(unit, style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
            ),
        ],
      ),
    );
  }
}
