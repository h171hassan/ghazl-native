import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/session.dart';
import '../common/company_logo.dart';

/// إعدادات الشركة: صفحة كاملة مقسّمة كروت زي برامج الصيانة العالمية.
/// أي حقل بيرجع من السيرفر في /company/settings بيبقى قابل للتعديل والحفظ،
/// وأي حقل لسه مفيش له مسار بيظهر معطّل بملاحظة «محتاج مسار على السيرفر».
class CompanySettingsScreen extends ConsumerStatefulWidget {
  const CompanySettingsScreen({super.key});

  @override
  ConsumerState<CompanySettingsScreen> createState() => _CompanySettingsScreenState();
}

class _CompanySettingsScreenState extends ConsumerState<CompanySettingsScreen> {
  final Map<String, TextEditingController> _ctl = {};
  Map<String, dynamic> _server = const {};
  final _current = TextEditingController();
  final _next = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _info;

  /// أسماء الحقول بالعربي (أي حقل جديد بيرجع من السيرفر بيظهر باسمه لو مش هنا).
  static const _labels = <String, String>{
    'name': 'اسم الشركة',
    'activity': 'النشاط',
    'logo': 'الشعار',
    'phone': 'الهاتف',
    'email': 'البريد الإلكتروني',
    'address': 'العنوان',
    'city': 'المدينة',
    'location': 'الموقع',
    'language': 'اللغة',
    'currency': 'العملة',
    'timezone': 'المنطقة الزمنية',
    'date_format': 'تنسيق التاريخ',
    'time_format': 'تنسيق الوقت',
    'week_start': 'أول أيام الأسبوع',
    'draft_tol_pct': 'نسبة التسامح %',
    'recurrence_days': 'نافذة التكرار (يوم)',
    'work_start': 'بداية يوم العمل',
    'work_end': 'نهاية يوم العمل',
    'alerts_phones': 'أرقام التنبيهات',
    'telegram_alerts': 'تنبيهات تليجرام',
    'daily_summary_time': 'وقت الملخص اليومي',
    'daily_summary': 'الملخص اليومي',
  };

  /// تجميع الحقول في كروت. أي حقل مش موجود هنا بيروح لكارت «إعدادات أخرى».
  static const _groupOf = <String, String>{
    'name': 'بيانات الشركة',
    'activity': 'بيانات الشركة',
    'logo': 'بيانات الشركة',
    'phone': 'التواصل',
    'email': 'التواصل',
    'address': 'التواصل',
    'city': 'التواصل',
    'location': 'التواصل',
    'language': 'الإقليمي',
    'currency': 'الإقليمي',
    'timezone': 'الإقليمي',
    'date_format': 'الإقليمي',
    'time_format': 'الإقليمي',
    'week_start': 'الإقليمي',
    'draft_tol_pct': 'إعدادات الصيانة',
    'recurrence_days': 'إعدادات الصيانة',
    'work_start': 'إعدادات الصيانة',
    'work_end': 'إعدادات الصيانة',
    'alerts_phones': 'الإشعارات',
    'telegram_alerts': 'الإشعارات',
    'daily_summary_time': 'الإشعارات',
    'daily_summary': 'الإشعارات',
  };

  static const _order = ['بيانات الشركة', 'التواصل', 'الإقليمي', 'إعدادات الصيانة', 'الإشعارات', 'إعدادات أخرى'];

  /// مفاتيح مش حقول إعدادات (معرّفات/تواريخ داخلية) — مش بتتعرض.
  static const _skip = {'id', 'company_id', 'created_at', 'updated_at', 'logo_updated_at', 'role'};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  TextEditingController _controller(String key) =>
      _ctl.putIfAbsent(key, () => TextEditingController());

  Future<void> _load() async {
    try {
      final raw = await ref.read(apiClientProvider).get('/company/settings');
      final map = raw is Map<String, dynamic> ? raw : <String, dynamic>{};
      _server = map;
      for (final e in map.entries) {
        if (_skip.contains(e.key)) continue;
        final v = e.value;
        if (v == null || v is Map || v is List) continue;
        _controller(e.key).text = v.toString();
      }
      await _loadLogo();
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
      _info = null;
    });
    final body = <String, dynamic>{};
    for (final e in _server.entries) {
      if (_skip.contains(e.key)) continue;
      final v = e.value;
      if (v == null || v is Map || v is List) continue;
      final cur = _controller(e.key).text.trim();
      if (cur.isNotEmpty && cur != v.toString()) body[e.key] = cur;
    }
    if (body.isEmpty) {
      setState(() {
        _saving = false;
        _error = 'مفيش حقول قابلة للحفظ على السيرفر لحد الآن';
      });
      return;
    }
    try {
      await ref.read(apiClientProvider).post('/company/settings', body: body);
      if (!mounted) return;
      setState(() => _info = 'اتحفظت الإعدادات');
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Uint8List? _logo;
  bool _logoBusy = false;

  Future<void> _loadLogo() async {
    if (_server['logo'] == null || _server['logo'].toString().isEmpty) return;
    try {
      final bytes = await ref.read(apiClientProvider).getBytes('/company/logo');
      if (bytes.isNotEmpty && mounted) setState(() => _logo = Uint8List.fromList(bytes));
    } catch (_) {}
  }

  Future<void> _pickLogo() async {
    // 480px / جودة 60 = عادة أقل من 60 كيلو — تحت حد السيرفر (200 كيلو).
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 480,
      maxHeight: 480,
      imageQuality: 60,
    );
    if (picked == null) return;
    setState(() => _logoBusy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await picked.readAsBytes();
      final b64 = base64Encode(bytes);
      // السيرفر بيقبل 280,000 حرف base64 كحد أقصى.
      if (b64.length > 280000) {
        if (mounted) setState(() => _logoBusy = false);
        messenger.showSnackBar(const SnackBar(
          content: Text('الصورة كبيرة — اختار صورة أصغر (أقصى حجم ~200 كيلو)'),
          duration: Duration(seconds: 5),
        ));
        return;
      }
      final name = picked.name.toLowerCase();
      final mime = name.endsWith('.png')
          ? 'image/png'
          : (name.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
      final dataUrl = 'data:$mime;base64,$b64';
      await ref.read(apiClientProvider).post('/company/logo', body: {'image': dataUrl});
      if (!mounted) return;
      setState(() {
        _logo = bytes;
        _server = {..._server, 'logo': 'set'};
      });
      // الشعار الجديد يظهر فورًا في كل الشاشات.
      ref.invalidate(companyLogoProvider);
      messenger.showSnackBar(const SnackBar(content: Text('اتحفظ شعار الشركة')));
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(
        content: Text('تعذّر رفع الشعار: $e'),
        duration: const Duration(seconds: 6),
      ));
    } finally {
      if (mounted) setState(() => _logoBusy = false);
    }
  }

  Future<void> _deleteLogo() async {
    setState(() => _logoBusy = true);
    try {
      await ref.read(apiClientProvider).post('/company/settings', body: {'logo_delete': true});
      if (!mounted) return;
      setState(() {
        _logo = null;
        _server = {..._server}..remove('logo');
      });
      ref.invalidate(companyLogoProvider);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتحذف الشعار')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذّر حذف الشعار: $e')));
    } finally {
      if (mounted) setState(() => _logoBusy = false);
    }
  }

  Future<void> _changePassword() async {
    if (_next.text.trim().length < 8) {
      setState(() => _error = 'كلمة المرور الجديدة لازم ٨ حروف على الأقل');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _info = null;
    });
    try {
      await ref.read(apiClientProvider).post('/me/password', body: {
        'current_password': _current.text,
        'new_password': _next.text.trim(),
      });
      if (!mounted) return;
      _current.clear();
      _next.clear();
      setState(() => _info = 'اتغيرت كلمة المرور');
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('إعدادات الشركة')),
      backgroundColor: GhazlTheme.bg,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                GhazlCard(
                  child: Row(
                    children: [
                      const IconTile(icon: Icons.apartment, color: GhazlTheme.navy, size: 40),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(me?.companyName ?? '—',
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                            Text('${me?.name ?? ''} · ${me?.role ?? ''}',
                                style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_error != null) _banner(_error!, bad: true),
                if (_info != null) _banner(_info!, bad: false),
                GhazlCard(
                  child: Row(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: GhazlTheme.bg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: GhazlTheme.line),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _logo == null
                            ? const Icon(Icons.apartment, color: GhazlTheme.muted)
                            : Image.memory(_logo!, fit: BoxFit.cover),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text('شعار الشركة',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                      ),
                      TextButton(
                        onPressed: _logoBusy ? null : _pickLogo,
                        child: const Text('تغيير', style: TextStyle(fontSize: 11.5)),
                      ),
                      TextButton(
                        onPressed: _logoBusy || _logo == null ? null : _deleteLogo,
                        child: const Text('حذف', style: TextStyle(fontSize: 11.5, color: GhazlTheme.danger)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                for (final g in _orderedGroups()) _groupCard(g.$1, g.$2),
                GhazlCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('كلمة المرور',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: GhazlTheme.navy)),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _current,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'كلمة المرور الحالية'),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _next,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة'),
                      ),
                      const SizedBox(height: 10),
                      FilledButton(
                        onPressed: _saving ? null : _changePassword,
                        child: const Text('تغيير كلمة المرور'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 60),
              ],
            ),
      floatingActionButton: _loading
          ? null
          : FloatingActionButton.extended(
              onPressed: _saving ? null : _save,
              backgroundColor: GhazlTheme.navy,
              foregroundColor: Colors.white,
              icon: _saving
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save_outlined),
              label: const Text('حفظ الإعدادات'),
            ),
    );
  }

  /// الكروت بترتيب ثابت، وكل كارت فيه مفاتيحه اللي راجعة من السيرفر فعلًا.
  List<(String, List<String>)> _orderedGroups() {
    final byGroup = <String, List<String>>{};
    for (final key in _server.keys) {
      if (_skip.contains(key)) continue;
      final v = _server[key];
      if (v == null || v is Map || v is List) continue;
      final g = _groupOf[key] ?? 'إعدادات أخرى';
      byGroup.putIfAbsent(g, () => <String>[]).add(key);
    }
    final out = <(String, List<String>)>[];
    for (final g in _order) {
      final keys = byGroup[g];
      if (keys != null && keys.isNotEmpty) out.add((g, keys));
    }
    return out;
  }

  Widget _groupCard(String title, List<String> keys) {
    return GhazlCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: GhazlTheme.navy)),
          const SizedBox(height: 8),
          for (final k in keys) _field(k, _labels[k] ?? k),
        ],
      ),
    );
  }

  Widget _field(String key, String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: TextField(
        controller: _controller(key),
        decoration: InputDecoration(labelText: label, isDense: true),
      ),
    );
  }

  Widget _banner(String text, {required bool bad}) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: (bad ? GhazlTheme.danger : const Color(0xFF15803D)).withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(text,
            style: TextStyle(fontSize: 12, color: bad ? GhazlTheme.danger : const Color(0xFF15803D))),
      );
}
