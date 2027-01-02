import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';

/// التنبيهات: رقم الواتساب، تفعيل التنبيهات، اختبار، والتقرير الأسبوعي.
class AlertsScreen extends ConsumerStatefulWidget {
  const AlertsScreen({super.key});

  @override
  ConsumerState<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends ConsumerState<AlertsScreen> {
  final _phone = TextEditingController();
  bool _enabled = true;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final raw = await ref.read(apiClientProvider).get('/alerts/settings');
      final m = raw is Map ? raw : <String, dynamic>{};
      final mine = m['mine'] is Map ? m['mine'] as Map : (m['number'] is Map ? m['number'] as Map : const {});
      setState(() {
        _phone.text = (mine['phone'] ?? m['phone'] ?? '').toString();
        _enabled = (mine['enabled'] ?? m['enabled'] ?? 1) != 0 && (mine['enabled'] ?? m['enabled'] ?? true) != false;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String t, {bool bad = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t), backgroundColor: bad ? GhazlTheme.danger : GhazlTheme.navy),
    );
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).post('/alerts/settings', body: {
        'to': _phone.text.trim(),
        'enabled': _enabled,
      });
      _snack('تم الحفظ');
    } on ApiException catch (e) {
      _snack(e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _test() async {
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).post('/alerts/test', body: {});
      _snack('اتبعتت رسالة تجريبية');
    } on ApiException catch (e) {
      _snack(e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _weekly() async {
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).post('/weekly/send', body: {});
      _snack('التقرير الأسبوعي اتبعت');
    } on ApiException catch (e) {
      _snack(e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('التنبيهات والتقرير الأسبوعي')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [
                GhazlCard(
                  child: Column(
                    children: [
                      TextField(
                        controller: _phone,
                        textDirection: TextDirection.ltr,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(labelText: 'رقم الواتساب للتنبيهات', hintText: '+201234567890'),
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        value: _enabled,
                        onChanged: (v) => setState(() => _enabled = v),
                        title: const Text('تنبيهاتي مفعّلة', style: TextStyle(fontSize: 13)),
                        contentPadding: EdgeInsets.zero,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _busy ? null : _test,
                              child: const Text('رسالة تجريبية'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton(
                              onPressed: _busy ? null : _save,
                              child: const Text('حفظ'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                GhazlCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('التقرير الأسبوعي', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text('ملخص أرقام المصنع بيتبعت للمديرين على واتساب/تيليجرام.',
                          style: TextStyle(fontSize: 11.5, color: Theme.of(context).textTheme.bodySmall?.color)),
                      const SizedBox(height: 10),
                      FilledButton(onPressed: _busy ? null : _weekly, child: const Text('إرسال التقرير الآن')),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
