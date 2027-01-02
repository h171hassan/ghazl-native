import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/theme.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';

/// حسابي: الصورة والاسم والبريد والدور + ربط تليجرام + إشعارات النظام + الخروج.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {

  Uint8List? _avatar;
  bool _hasAvatar = false;
  bool? _push;
  bool _busy = false;

  ApiClient get _api => ref.read(apiClientProvider);

  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _jobTitle = TextEditingController();
  final _gender = TextEditingController();
  final _birth = TextEditingController();
  final _address = TextEditingController();
  final _altEmail = TextEditingController();
  final _about = TextEditingController();
  final _curPass = TextEditingController();
  Map<String, dynamic> _me = const {};
  bool _savingProfile = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  void dispose() {
    for (final c in [_name, _username, _email, _phone, _jobTitle, _gender, _birth, _address, _altEmail, _about, _curPass]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final me = await _api.get('/me');
      if (me is Map<String, dynamic>) {
        _me = me;
        _name.text = (me['name'] ?? '').toString();
        _username.text = (me['username'] ?? '').toString();
        _email.text = (me['email'] ?? '').toString();
        _phone.text = (me['phone'] ?? '').toString();
        _jobTitle.text = (me['job_title'] ?? '').toString();
        _gender.text = (me['gender'] ?? '').toString();
        _birth.text = (me['birth_date'] ?? '').toString();
        _address.text = (me['address'] ?? '').toString();
        _altEmail.text = (me['alt_email'] ?? '').toString();
        _about.text = (me['about'] ?? '').toString();
      }
      final has = (me is Map) && (me['has_avatar'] == true);
      if (!mounted) return;
      setState(() => _hasAvatar = has);
      if (has) {
        final bytes = await _api.getBytes('/me/avatar');
        if (!mounted) return;
        setState(() => _avatar = Uint8List.fromList(bytes));
      }
      final push = await _api.get('/me/push');
      if (!mounted) return;
      setState(() => _push = push is Map ? push['enabled'] == true : null);
    } catch (_) {}
  }

  /// حفظ البيانات الشخصية على /me (الحقول الرسمية من السيرفر).
  /// تغيير اسم المستخدم أو البريد بيحتاج كلمة المرور الحالية.
  Future<void> _saveProfile() async {
    setState(() => _savingProfile = true);
    final fields = <String, TextEditingController>{
      'name': _name,
      'job_title': _jobTitle,
      'phone': _phone,
      'gender': _gender,
      'birth_date': _birth,
      'address': _address,
      'alt_email': _altEmail,
      'about': _about,
      'username': _username,
      'email': _email,
    };
    final body = <String, dynamic>{};
    for (final e in fields.entries) {
      final v = e.value.text.trim();
      if (v.isEmpty) continue;
      if (v != (_me[e.key] ?? '').toString()) body[e.key] = v;
    }
    if (body.isEmpty) {
      setState(() => _savingProfile = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('مفيش تغيير')));
      return;
    }
    if (body.containsKey('username') || body.containsKey('email')) {
      if (_curPass.text.isEmpty) {
        setState(() => _savingProfile = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تغيير اسم المستخدم أو البريد محتاج كلمة المرور الحالية')),
        );
        return;
      }
      body['current_password'] = _curPass.text;
    }
    try {
      final res = await _api.post('/me', body: body);
      if (!mounted) return;
      if (res is Map<String, dynamic>) _me = {..._me, ...res};
      _curPass.clear();
      await ref.read(sessionProvider.notifier).restore();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتحفظت البيانات')));
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_profileError(e))));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذّر الحفظ: $e')));
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  /// رسائل أخطاء السيرفر بالعربي بدل الكود.
  String _profileError(ApiException e) {
    final raw = e.message;
    if (raw.contains('wrong_current_password')) return 'كلمة المرور الحالية غلط';
    if (raw.contains('username_taken')) return 'اسم المستخدم محجوز، جرّب غيره';
    if (raw.contains('email_taken')) return 'البريد مستخدم بحساب تاني';
    if (raw.contains('username_rules')) return 'اسم المستخدم ٣–٣٠ حرف لاتيني صغير/أرقام/._- بس';
    return raw;
  }

  Future<void> _pickAvatar() async {
    final picker = ImagePicker();
    final x = await picker.pickImage(source: ImageSource.gallery, maxWidth: 512, imageQuality: 80);
    if (x == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await x.readAsBytes();
      final dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      await _api.post('/me/avatar', body: {'image': dataUrl});
      if (!mounted) return;
      setState(() {
        _avatar = bytes;
        _hasAvatar = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتحفظت صورة الحساب')));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذّر رفع الصورة: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteAvatar() async {
    try {
      await _api.post('/me/avatar/delete', body: const {});
      if (!mounted) return;
      setState(() {
        _avatar = null;
        _hasAvatar = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذّر الحذف: $e')));
      }
    }
  }

  Future<void> _togglePush(bool v) async {
    setState(() => _push = v);
    try {
      await _api.post('/me/push', body: {'enabled': v});
    } catch (e) {
      if (mounted) {
        setState(() => _push = !v);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذّر الحفظ: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    final src = (me?.name.isNotEmpty == true ? me!.name : (me?.username ?? ''));
    final initials = src.length <= 2 ? src : src.substring(0, 2);
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                GestureDetector(
                  onTap: _busy ? null : _pickAvatar,
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: GhazlTheme.tile,
                      image: _avatar != null
                          ? DecorationImage(image: MemoryImage(_avatar!), fit: BoxFit.cover)
                          : null,
                    ),
                    child: _avatar == null
                        ? Center(
                            child: Text(initials,
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: GhazlTheme.navy)),
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(me?.name ?? '', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                      Text(me?.email ?? '', style: const TextStyle(fontSize: 12, color: GhazlTheme.muted)),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          TextButton(
                            onPressed: _busy ? null : _pickAvatar,
                            child: Text(_hasAvatar ? 'تغيير الصورة' : 'إضافة صورة'),
                          ),
                          if (_hasAvatar)
                            TextButton(
                              onPressed: _deleteAvatar,
                              child: const Text('حذف', style: TextStyle(color: GhazlTheme.danger)),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('بياناتي',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: GhazlTheme.navy)),
                const SizedBox(height: 8),
                TextField(controller: _name, decoration: const InputDecoration(labelText: 'الاسم الكامل', isDense: true)),
                const SizedBox(height: 8),
                TextField(controller: _jobTitle, decoration: const InputDecoration(labelText: 'المسمى الوظيفي', isDense: true)),
                const SizedBox(height: 8),
                TextField(controller: _username, decoration: const InputDecoration(labelText: 'اسم المستخدم', isDense: true)),
                const SizedBox(height: 8),
                TextField(controller: _email, decoration: const InputDecoration(labelText: 'البريد الإلكتروني', isDense: true)),
                const SizedBox(height: 8),
                TextField(controller: _altEmail, decoration: const InputDecoration(labelText: 'بريد بديل', isDense: true)),
                const SizedBox(height: 8),
                TextField(controller: _phone, decoration: const InputDecoration(labelText: 'الهاتف', isDense: true)),
                const SizedBox(height: 8),
                TextField(controller: _address, decoration: const InputDecoration(labelText: 'العنوان', isDense: true)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _gender.text.isEmpty ? '' : _gender.text,
                        decoration: const InputDecoration(labelText: 'النوع', isDense: true),
                        items: const [
                          DropdownMenuItem(value: '', child: Text('—')),
                          DropdownMenuItem(value: 'male', child: Text('ذكر')),
                          DropdownMenuItem(value: 'female', child: Text('أنثى')),
                        ],
                        onChanged: (v) => setState(() => _gender.text = v ?? ''),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _birth,
                        decoration: const InputDecoration(labelText: 'تاريخ الميلاد (YYYY-MM-DD)', isDense: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(controller: _about, maxLines: 2, decoration: const InputDecoration(labelText: 'نبذة', isDense: true)),
                const SizedBox(height: 8),
                TextField(
                  controller: _curPass,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'كلمة المرور الحالية (لو بتغيّر اسم المستخدم أو البريد)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: _savingProfile ? null : _saveProfile,
                  child: _savingProfile
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('حفظ البيانات'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              ListTile(
                title: const Text('الشركة'),
                trailing: Text(me?.companyName ?? '', style: const TextStyle(color: GhazlTheme.muted)),
              ),
              const Divider(height: 1),
              ListTile(
                title: const Text('الدور'),
                trailing: Text(me?.role ?? '', style: const TextStyle(color: GhazlTheme.muted)),
              ),
              const Divider(height: 1),
              ListTile(
                title: const Text('اسم المستخدم'),
                trailing: Text(me?.username ?? '', style: const TextStyle(color: GhazlTheme.muted)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.telegram, color: GhazlTheme.navy),
                title: const Text('ربط تليجرام'),
                subtitle: const Text('حالة الربط، كود الربط، وفك الربط'),
                trailing: const Icon(Icons.chevron_left, size: 20),
                onTap: () => context.push('/settings/telegram'),
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: const Icon(Icons.notifications_active_outlined, color: GhazlTheme.navy),
                title: const Text('إشعارات النظام'),
                subtitle: const Text('مكالمة واردة ورسايل جديدة بتوصل كإشعار من التطبيق نفسه'),
                value: _push ?? true,
                onChanged: _togglePush,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: () async {
            await ref.read(sessionProvider.notifier).signOut();
            if (context.mounted) context.go('/login?cleared=1');
          },
          style: OutlinedButton.styleFrom(
              foregroundColor: GhazlTheme.danger, minimumSize: const Size.fromHeight(46)),
          child: const Text('تسجيل الخروج'),
        ),
      ],
    );
  }
}
