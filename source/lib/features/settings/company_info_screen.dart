import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/access.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';
import '../common/company_logo.dart';

/// بيانات الشركة — قراءة فقط لكل الموظفين.
/// المدير بس هو اللي يشوف زرار «تعديل» اللي بيوديه لإعدادات الشركة.
class CompanyInfoScreen extends ConsumerStatefulWidget {
  const CompanyInfoScreen({super.key});

  @override
  ConsumerState<CompanyInfoScreen> createState() => _CompanyInfoScreenState();
}

class _CompanyInfoScreenState extends ConsumerState<CompanyInfoScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _data = const {};

  /// أسماء عربية للحقول المعروفة (أي حقل تاني بيظهر باسمه زي ما هو).
  static const _labels = <String, String>{
    'name': 'اسم الشركة',
    'description': 'الوصف',
    'contact_name': 'مسؤول التواصل',
    'contact_email': 'البريد الإلكتروني',
    'contact_phone': 'الهاتف',
    'status': 'الحالة',
    'activity': 'النشاط',
    'phone': 'الهاتف',
    'email': 'البريد الإلكتروني',
    'address': 'العنوان',
    'city': 'المدينة',
    'location': 'الموقع',
    'language': 'اللغة',
    'currency': 'العملة',
    'timezone': 'المنطقة الزمنية',
    'work_start': 'بداية يوم العمل',
    'work_end': 'نهاية يوم العمل',
    'alerts_phones': 'أرقام التنبيهات',
  };

  /// حقول مش بتتعرض للقراءة (أسرار/إعدادات حساسة).
  static const _hidden = <String>{
    'logo',
    'logo_url',
    'id',
    'telegram_alerts',
    'daily_summary',
    'daily_summary_time',
    'draft_tol_pct',
    'recurrence_days',
    'date_format',
    'time_format',
    'week_start',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    // المصدر الأساسي: /company/info (متاح لأي عضو نشط). لو مش متاح على السيرفر
    // بنرجع لـ/company/settings اللي بيرجع حقول تعريفية بس لغير المدير.
    try {
      final raw = await ref.read(apiClientProvider).get('/company/info');
      final map = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      if (!mounted) return;
      setState(() {
        _data = map;
        _loading = false;
      });
      return;
    } on ApiException catch (e) {
      try {
        final raw = await ref.read(apiClientProvider).get('/company/settings');
        final map = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
        if (!mounted) return;
        setState(() {
          _data = map;
          _loading = false;
        });
        return;
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = 'GET /company/info: ${e.message}';
        });
        return;
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  String get _name {
    final n = (_data['name'] ?? '').toString().trim();
    if (n.isNotEmpty) return n;
    return ref.read(sessionProvider).value?.companyName ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    final access = ref.watch(accessProvider);
    // زرار التعديل للمدير بس (نفس شرط صفحة الإعدادات).
    final canEdit = access.can('settings_company') && me?.isManager == true;
    return Scaffold(
      appBar: AppBar(
        title: const Text('بيانات الشركة'),
        actions: [
          if (canEdit)
            TextButton.icon(
              onPressed: () => context.push('/settings/company'),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('تعديل'),
            ),
        ],
      ),
      backgroundColor: GhazlTheme.bg,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 30),
                children: [
                  GhazlCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        const CompanyLogo(size: 64, radius: 16),
                        const SizedBox(height: 10),
                        Text(
                          _name.isEmpty ? 'شركتك' : _name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'بيانات الشركة للعرض فقط',
                          style: TextStyle(fontSize: 11, color: Theme.of(context).textTheme.bodySmall?.color),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  ..._rows(),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    GhazlCard(
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline, color: Color(0xFFB45309), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'مقدرناش نجيب كل بيانات الشركة من السيرفر — اللي ظاهر فوق هو المتاح.\n$_error',
                              style: const TextStyle(fontSize: 11.5, height: 1.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (canEdit) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => context.push('/settings/company'),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('تعديل بيانات الشركة'),
                        style: FilledButton.styleFrom(
                          backgroundColor: GhazlTheme.navy,
                          minimumSize: const Size.fromHeight(46),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  List<Widget> _rows() {
    final entries = <MapEntry<String, String>>[];
    _data.forEach((k, v) {
      if (_hidden.contains(k)) return;
      if (v == null || v is Map || v is List) return;
      final s = v.toString().trim();
      if (s.isEmpty) return;
      // مفيش أي حقل سري بيتعرض.
      final lower = k.toLowerCase();
      if (lower.contains('pass') || lower.contains('token') || lower.contains('secret')) return;
      entries.add(MapEntry(_labels[k] ?? k, s));
    });
    if (entries.isEmpty) {
      final name = _name;
      return [
        if (name.isNotEmpty)
          GhazlCard(
            child: Row(
              children: [
                const Icon(Icons.apartment_outlined, color: GhazlTheme.navy, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text('اسم الشركة: $name', style: const TextStyle(fontSize: 13))),
              ],
            ),
          ),
      ];
    }
    return [
      GhazlCard(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Column(
          children: [
            for (final e in entries)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 110,
                      child: Text(e.key,
                          style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                    ),
                    Expanded(
                      child: SelectableText(e.value,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ];
  }
}
