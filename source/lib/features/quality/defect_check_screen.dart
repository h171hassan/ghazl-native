import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';

const machineTypes = <String, String>{
  'spinning': 'غزل',
  'drawing': 'سحب',
  'carding': 'كرد',
  'twisting': 'برم',
};

/// فحص عيب: نوع الماكينة + الطول الموجي → نتيجة من مرجع العيوب.
class DefectCheckScreen extends ConsumerStatefulWidget {
  const DefectCheckScreen({super.key});

  @override
  ConsumerState<DefectCheckScreen> createState() => _DefectCheckScreenState();
}

class _DefectCheckScreenState extends ConsumerState<DefectCheckScreen> {
  final _len = TextEditingController();
  final _kw = TextEditingController();
  String _mt = 'spinning';
  bool _busy = false;
  String? _err;
  List<Map<String, dynamic>> _results = const [];

  @override
  void dispose() {
    _len.dispose();
    _kw.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final raw = _len.text.trim();
    final vals = raw
        .split(RegExp(r'[,\s]+'))
        .where((s) => s.isNotEmpty)
        .map((s) => double.tryParse(s))
        .whereType<double>()
        .toList();
    if (vals.isEmpty) {
      setState(() => _err = 'ادخل طول موجي صحيح بالأرقام (سم)');
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
      _results = const [];
    });
    try {
      final rawList = await ref.read(apiClientProvider).get('/refs');
      final refs = (rawList as List? ?? const []).whereType<Map<String, dynamic>>().toList();
      final kw = _kw.text.trim();
      final out = <Map<String, dynamic>>[];
      for (final r in refs) {
        if ((r['machine_type'] ?? '') != _mt) continue;
        final mn = (r['min_cm'] as num?)?.toDouble() ?? 0;
        final mx = (r['max_cm'] as num?)?.toDouble() ?? 0;
        final hit = vals.any((v) => v >= mn && v <= mx);
        if (!hit) continue;
        if (kw.isNotEmpty) {
          final hay = '${r['cause']} ${r['location']} ${r['solution']}';
          if (!hay.contains(kw)) continue;
        }
        out.add({...r, '_len': vals.firstWhere((v) => v >= mn && v <= mx)});
      }
      setState(() => _results = out);
    } on ApiException catch (e) {
      setState(() => _err = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GhazlTheme.bg,
      appBar: AppBar(title: const Text('فحص عيب')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          const Text(
            'ادخل نوع الماكينة والطول الموجي (المسافة بين تكرار العيب على الخيط، مش طول الجزء التالف).',
            style: TextStyle(fontSize: 11.5, color: GhazlTheme.muted),
          ),
          const SizedBox(height: 12),
          DropdownButton<String>(
            value: _mt,
            isExpanded: true,
            items: machineTypes.entries
                .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                .toList(),
            onChanged: (v) => setState(() => _mt = v ?? _mt),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _len,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'الطول الموجي (سم)',
              hintText: 'مثال: 2.5 أو 2.5, 4',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _kw,
            decoration: const InputDecoration(labelText: 'كلمة من الوصف (اختياري)'),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _busy ? null : _run,
            child: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('استخراج النتيجة'),
          ),
          if (_err != null) ...[
            const SizedBox(height: 10),
            Text(_err!, style: const TextStyle(color: GhazlTheme.danger, fontSize: 12)),
          ],
          if (!_busy && _err == null && _results.isEmpty && _len.text.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('مفيش نتيجة مطابقة في المرجع للبيانات دي.', style: TextStyle(fontSize: 12)),
          ],
          const SizedBox(height: 14),
          for (final r in _results) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: GhazlTheme.navy2.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${r['min_cm']} – ${r['max_cm']} سم',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: GhazlTheme.navy),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _row('المكان المحتمل', r['location']),
                    _row('السبب', r['cause']),
                    _row('الحل', r['solution']),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  Widget _row(String label, dynamic value) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: RichText(
          text: TextSpan(
            style: const TextStyle(fontSize: 12, color: GhazlTheme.ink, height: 1.4),
            children: [
              TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w800)),
              TextSpan(text: (value ?? '').toString()),
            ],
          ),
        ),
      );
}
