import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/session.dart';
import '../../app/ui.dart';

/// تسجيل شركة جديدة (kind=company) أو طلب اشتراك موظف (kind=employee).
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, required this.kind});
  final String kind;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _company = TextEditingController();
  final _phone = TextEditingController();
  final _note = TextEditingController();
  String _role = 'production';
  bool _busy = false;
  String? _error;
  String? _done;

  bool get _isCompany => widget.kind == 'company';

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _company, _phone, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    final email = _email.text.trim();
    final password = _password.text;
    final company = _company.text.trim();
    if (name.isEmpty || email.isEmpty || password.length < 8 || company.isEmpty) {
      setState(() => _error = 'اكتب الاسم والإيميل وشركة صحيحة وكلمة مرور ٨ حروف على الأقل');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(apiClientProvider).post('/auth/register', body: {
        'kind': _isCompany ? 'company' : 'employee',
        'name': name,
        'email': email,
        'password': password,
        'company_name': company,
        if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
        if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
        if (!_isCompany) 'role': _role,
        'website': '',
      });
      if (!mounted) return;
      setState(() => _done = _isCompany
          ? 'تم تسجيل الشركة. الطلب محتاج موافقة إدارة المنصة، وبعد الموافقة تقدر تدخل بنفس الإيميل والباسورد.'
          : 'تم إرسال طلب الاشتراك لمدير الشركة. أول ما يوافق تقدر تدخل.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isCompany ? 'تسجيل شركة جديدة' : 'طلب اشتراك موظف')),
      backgroundColor: GhazlTheme.bg,
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_done != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_done!, style: TextStyle(fontSize: 13, color: Colors.green.shade800)),
                    const SizedBox(height: 10),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: GhazlTheme.navy),
                      onPressed: () => closeDialog(context),
                      child: const Text('رجوع للدخول'),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'الاسم'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _password,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'كلمة المرور (٨ حروف على الأقل)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _company,
              decoration: InputDecoration(
                labelText: _isCompany ? 'اسم الشركة' : 'اسم الشركة اللي بتشتغل فيها',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'رقم الموبايل (اختياري)'),
            ),
            if (!_isCompany) ...[
              const SizedBox(height: 8),
              DropdownButton<String>(
                value: _role,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 'production', child: Text('إنتاج')),
                  DropdownMenuItem(value: 'technician', child: Text('فنيين')),
                  DropdownMenuItem(value: 'quality', child: Text('جودة')),
                  DropdownMenuItem(value: 'maintenance', child: Text('صيانة')),
                  DropdownMenuItem(value: 'accounts', child: Text('حسابات')),
                ],
                onChanged: (v) => setState(() => _role = v ?? 'production'),
              ),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: _note,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)'),
            ),
            const SizedBox(height: 14),
            if (_error != null) ...[
              Text(_error!, style: const TextStyle(color: GhazlTheme.danger, fontSize: 12.5)),
              const SizedBox(height: 8),
            ],
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: GhazlTheme.navy, minimumSize: const Size.fromHeight(48)),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(_isCompany ? 'تسجيل الشركة' : 'إرسال الطلب'),
            ),
          ],
        ],
      ),
    );
  }
}
