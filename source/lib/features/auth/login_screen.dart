import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../app/version.dart';
import '../../core/api_client.dart';
import '../../core/secure_store.dart';
import '../../core/session.dart';
import '../common/company_logo.dart';
import '../../app/ui.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.cleared = false});

  /// بعد تسجيل الخروج: الحقول تظهر فاضية، لكن البيانات محفوظة وبترجع
  /// تلقائي في أول فتحة جديدة لشاشة الدخول.
  final bool cleared;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _remember = true;
  bool _showPass = false;
  String? _error;
  final _passFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  /// مبنحطش البريد والباسورد في الخانات — بيانات الدخول بتفضل في التخزين الآمن
  /// والتطبيق بيدخل لوحده؛ شاشة الدخول مش بتعرضها.
  /// تعبئة بيانات الدخول المحفوظة (لو المستخدم طلب «احفظني») — تعبئة بس،
  /// مش دخول تلقائي. بعد الخروج البيانات تفضل هنا لحد ما يدخل بنفسه.
  Future<void> _prefill() async {
    try {
      final saved = await SecureStore.load();
      if (saved == null) return;
      if (!mounted) return;
      setState(() {
        _email.text = saved.email;
        _password.text = saved.password;
        _remember = true;
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _passFocus.dispose();
    super.dispose();
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  String? _validate() {
    final email = _email.text.trim();
    if (email.isEmpty) return 'اكتب البريد الإلكتروني';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) return 'البريد الإلكتروني مش صحيح';
    if (_password.text.isEmpty) return 'اكتب كلمة المرور';
    if (_password.text.length < 6) return 'كلمة المرور قصيرة';
    return null;
  }

  Future<void> _submit() async {
    final local = _validate();
    if (local != null) {
      setState(() => _error = local);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .signIn(_email.text.trim(), _password.text)
          .timeout(
            const Duration(seconds: 30),
            onTimeout: () => throw ApiException(
                message: 'السيرفر مش بيرد خلال ٣٠ ثانية — راجع النت وجرّب تاني'),
          );
      // الجلسة تفضل مفتوحة لحد ما المستخدم يعمل خروج بنفسه:
      // بنحفظ بيانات الدخول دائمًا عشان الدخول الصامت يشتغل بعد قفل التطبيق.
      await SecureStore.save(_email.text.trim(), _password.text);
      if (!mounted) return;
      context.go('/home');
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// استعادة كلمة المرور: طلب كود على تليجرام أو البريد، وبعدين الكود + كلمة مرور جديدة.
  Future<void> _forgotPassword() async {
    final id = TextEditingController(text: _email.text.trim());
    final code = TextEditingController();
    final newPass = TextEditingController();
    String channel = 'telegram';
    String? err;
    var step = 0; // 0 = طلب الكود، 1 = إدخال الكود
    final messenger = ScaffoldMessenger.of(context);

    final done = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: const Text('استعادة كلمة المرور'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (step == 0) ...[
                TextField(
                  controller: id,
                  decoration: const InputDecoration(labelText: 'البريد أو اسم المستخدم'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: RadioListTile<String>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: 'telegram',
                        // ignore: deprecated_member_use
                        groupValue: channel,
                        // ignore: deprecated_member_use
                        onChanged: (v) => setSt(() => channel = v ?? 'telegram'),
                        title: const Text('تليجرام', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    Expanded(
                      child: RadioListTile<String>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: 'email',
                        // ignore: deprecated_member_use
                        groupValue: channel,
                        // ignore: deprecated_member_use
                        onChanged: (v) => setSt(() => channel = v ?? 'telegram'),
                        title: const Text('البريد', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                TextField(
                  controller: code,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'الكود اللي وصلك'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: newPass,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة (٨ حروف على الأقل)'),
                ),
              ],
              if (err != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(err!, style: const TextStyle(fontSize: 11.5, color: GhazlTheme.danger)),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => closeDialog(c, false), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () async {
                final who = id.text.trim();
                if (who.isEmpty) {
                  setSt(() => err = 'اكتب بريدك أو اسم المستخدم');
                  return;
                }
                try {
                  if (step == 0) {
                    final res = await ref
                        .read(apiClientProvider)
                        .post('/auth/forgot', body: {'id': who, 'channel': channel});
                    final ok = res is Map ? res['ok'] == true : true;
                    if (!ok) {
                      final e = (res is Map ? res['error'] : '').toString();
                      setSt(() => err = _forgotError(e));
                      return;
                    }
                    setSt(() {
                      err = null;
                      step = 1;
                    });
                  } else {
                    if (newPass.text.trim().length < 8) {
                      setSt(() => err = 'كلمة المرور ٨ حروف على الأقل');
                      return;
                    }
                    final res = await ref.read(apiClientProvider).post('/auth/reset', body: {
                      'id': who,
                      'code': code.text.trim(),
                      'new_password': newPass.text.trim(),
                    });
                    final ok = res is Map ? res['ok'] == true : true;
                    if (!ok) {
                      final e = (res is Map ? res['error'] : '').toString();
                      setSt(() => err = _forgotError(e));
                      return;
                    }
                    if (c.mounted) closeDialog(c, true);
                  }
                } catch (e) {
                  setSt(() => err = 'تعذّر إكمال الطلب: $e');
                }
              },
              child: Text(step == 0 ? 'إرسال الكود' : 'تغيير كلمة المرور'),
            ),
          ],
        ),
      ),
    );
    if (done == true) {
      messenger.showSnackBar(const SnackBar(content: Text('اتغيرت كلمة المرور — سجّل دخول بالجديدة')));
    }
  }

  String _forgotError(String code) => switch (code) {
        'not_found' => 'مفيش حساب بالبيانات دي',
        'too_soon' => 'طلب كود جديد بعد شوية — في كود اتبعت قريب',
        'no_telegram' => 'الحساب مش مربوط بتليجرام — جرّب قناة البريد',
        'no_email' => 'مفيش بريد مسجل — جرّب تليجرام',
        'missing_id' => 'اكتب البريد أو اسم المستخدم',
        'bad_code' => 'الكود غلط',
        'no_code' => 'مفيش كود مطلوب — اطلب كود الأول',
        'expired' => 'الكود انتهت صلاحيته — اطلب واحد جديد',
        'too_many' => 'محاولات كتير — استنى شوية',
        'short_password' => 'كلمة المرور قصيرة (٨ حروف على الأقل)',
        _ => 'تعذّر إكمال الطلب ($code)',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: CompanyLogo(size: 64, radius: 16)),
                    const SizedBox(height: 10),
                    const Center(
                      child: Text('إدارة شركات الغزل',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 4),
                    const Center(
                      child: Text('الدخول بحساب الموظف',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12.5, color: GhazlTheme.muted)),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      onChanged: (_) => _clearError(),
                      onSubmitted: (_) => _passFocus.requestFocus(),
                      decoration: const InputDecoration(labelText: 'البريد الإلكتروني', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _password,
                      focusNode: _passFocus,
                      obscureText: !_showPass,
                      textDirection: TextDirection.ltr,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.password],
                      onChanged: (_) => _clearError(),
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'كلمة المرور',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: _showPass ? 'إخفاء' : 'إظهار',
                          onPressed: () => setState(() => _showPass = !_showPass),
                          icon: Icon(_showPass ? Icons.visibility_off : Icons.visibility, size: 20),
                        ),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(_error!, style: const TextStyle(color: GhazlTheme.danger, fontSize: 12.5)),
                      const SizedBox(height: 2),
                      const Text('الاتصال: textiles-analysis.pages.dev/api/v2',
                          style: TextStyle(fontSize: 9.5, color: GhazlTheme.muted)),
                    ],
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Checkbox(
                          value: _remember,
                          onChanged: (v) => setState(() => _remember = v ?? true),
                          visualDensity: VisualDensity.compact,
                        ),
                        const Expanded(
                          child: Text('احفظني — الدخول تلقائي المرة الجاية',
                              style: TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      style: FilledButton.styleFrom(backgroundColor: GhazlTheme.navy, minimumSize: const Size.fromHeight(48)),
                      child: _busy
                          ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('دخول'),
                    ),
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: _busy ? null : _forgotPassword,
                      child: const Text('نسيت كلمة المرور؟', style: TextStyle(fontSize: 12.5)),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        TextButton(
                          onPressed: _busy ? null : () => context.push('/register?kind=company'),
                          child: const Text('تسجيل شركة جديدة', style: TextStyle(fontSize: 12)),
                        ),
                        TextButton(
                          onPressed: _busy ? null : () => context.push('/register?kind=employee'),
                          child: const Text('طلب اشتراك موظف', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text('مفيش دخول مالك في التطبيق ده — المالك له تطبيق منفصل.',
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                    const SizedBox(height: 6),
                    Text('Ghazl Management · نسخة $kAppVersion',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 10.5, color: GhazlTheme.muted)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
