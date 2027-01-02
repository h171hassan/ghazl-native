import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import 'member_card_screen.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../data/models/ops.dart';
import '../../app/ui.dart';

/// الموظفون: قائمة الفريق، طلبات الانضمام، وإضافة عضو جديد.
/// الشاشة للقراءة لكل الأدوار، وأزرار الإدارة بتظهر للمدير فقط.
class TeamScreen extends ConsumerStatefulWidget {
  const TeamScreen({super.key});

  @override
  ConsumerState<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends ConsumerState<TeamScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  late Future<List<Map<String, dynamic>>> _future;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  ApiClient get _api => ref.read(apiClientProvider);

  Future<List<Map<String, dynamic>>> _load() async {
    final raw = await _api.get('/members');
    return ((raw is Map ? raw['members'] : raw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  void _reload() => setState(() => _future = _load());

  void _snack(String text, {bool bad = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: bad ? GhazlTheme.danger : GhazlTheme.navy,
    ));
  }

  Future<void> _act(String path, String username, String doneText) async {
    setState(() => _busy = true);
    try {
      await _api.post(path, body: {'username': username});
      _snack(doneText);
      _reload();
    } on ApiException catch (e) {
      _snack(e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmRevoke(Map<String, dynamic> r) async {
    final name = (r['name'] ?? r['username'] ?? '').toString();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('إلغاء العضوية'),
        content: Text('هيتم إلغاء وصول "$name" للشركة. الحساب نفسه بيفضل موجود.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: GhazlTheme.danger),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _act('/members/revoke', (r['username'] ?? '').toString(), 'تم إلغاء العضوية');
    }
  }

  Future<void> _openAddSheet() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _AddMemberSheet(),
    );
    if (added == true) _reload();
  }

  /// دليل الموظفين: الدور والحالة والمساهمات (تقارير/حالات/ملفات) — للمدير.
  Future<void> _directory() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final raw = await _api.get('/hr/employees');
      final rows = raw is List ? raw : const [];
      if (!mounted) return;
      const roleAr = {
        'manager': 'مدير',
        'production': 'تشغيل',
        'quality': 'جودة',
        'maintenance': 'صيانة',
        'accounts': 'حسابات',
      };
      const statusAr = {
        'active': 'نشط',
        'pending': 'بانتظار الموافقة',
        'revoked': 'موقوف',
        'left': 'غادر',
      };
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => ListView(
          padding: const EdgeInsets.all(14),
          children: [
            const Text('دليل الموظفين', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            if (rows.isEmpty) const Text('لا موظفين', style: TextStyle(fontSize: 13)),
            for (final r in rows.whereType<Map>())
              ListTile(
                dense: true,
                title: Text((r['name'] ?? r['username'] ?? '').toString(),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                subtitle: Text(
                  '${roleAr[(r['role'] ?? '').toString()] ?? r['role']} · '
                  '${statusAr[(r['status'] ?? '').toString()] ?? r['status']} · '
                  'تقارير ${r['reports'] ?? 0} · حالات ${r['cases'] ?? 0} · ملفات ${r['files'] ?? 0}',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
          ],
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذر التحميل: $e')));
    }
  }
  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    final canManage = me?.role == 'manager';
    return Scaffold(
      backgroundColor: GhazlTheme.bg,
      appBar: AppBar(
        title: const Text('الموظفون'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'الفريق'),
            Tab(text: 'الطلبات'),
            Tab(text: 'إضافة'),
          ],
        ),
        actions: [
          if (canManage)
            IconButton(
              tooltip: 'صلاحيات الصفحات',
              icon: const Icon(Icons.lock_outline),
              onPressed: () => context.push('/team/permissions'),
            ),
          if (canManage)
            IconButton(
              tooltip: 'لوحة الشركة (إحصائيات وفريق ودعوات)',
              onPressed: () => context.push('/team/admin'),
              icon: const Icon(Icons.insights_outlined),
            ),
          if (canManage)
            IconButton(
              tooltip: 'دليل الموظفين',
              onPressed: _directory,
              icon: const Icon(Icons.badge_outlined),
            ),
          IconButton(onPressed: _busy ? null : _reload, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${snap.error}', textAlign: TextAlign.center, style: const TextStyle(color: GhazlTheme.danger)),
                    const SizedBox(height: 8),
                    OutlinedButton(onPressed: _reload, child: const Text('جرّب تاني')),
                  ],
                ),
              ),
            );
          }
          final rows = snap.data ?? const <Map<String, dynamic>>[];
          final active = rows.where((r) => (r['status'] ?? '') == 'active').toList();
          final pending = rows.where((r) => (r['status'] ?? '') == 'pending').toList();
          return TabBarView(
            controller: _tabs,
            children: [
              _memberList(active, canManage, empty: 'مفيش موظفين'),
              _pendingList(pending, canManage),
              _addTab(canManage),
            ],
          );
        },
      ),
    );
  }

  Widget _memberList(List<Map<String, dynamic>> rows, bool canManage, {required String empty}) {
    if (rows.isEmpty) return Center(child: Text(empty));
    return RefreshIndicator(
      onRefresh: () async => _reload(),
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: rows.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final r = rows[i];
          final name = (r['name'] ?? r['username'] ?? '').toString();
          final role = (r['role'] ?? '').toString();
          final online = r['online'] == true;
          return Card(
            child: ListTile(
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => MemberCardScreen(member: r, canManage: canManage),
              )),
              leading: CircleAvatar(
                backgroundColor: GhazlTheme.navy.withValues(alpha: 0.12),
                child: Text(
                  name.isEmpty ? '?' : name.substring(0, 1),
                  style: const TextStyle(color: GhazlTheme.navy, fontWeight: FontWeight.w800),
                ),
              ),
              title: Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              subtitle: Text(
                '${deptAr[role] ?? role} · ${(r['username'] ?? '').toString()}${online ? ' · متصل الآن' : ''}\nاضغط لعرض الكارت الكامل',
                style: const TextStyle(fontSize: 11, color: GhazlTheme.muted),
              ),
              trailing: canManage
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'تغيير كلمة المرور',
                          onPressed: _busy ? null : () => _resetPassword(r),
                          icon: const Icon(Icons.key_outlined, size: 20, color: GhazlTheme.navy),
                        ),
                        IconButton(
                          tooltip: 'إلغاء العضوية',
                          onPressed: _busy ? null : () => _confirmRevoke(r),
                          icon: const Icon(Icons.person_remove_outlined, size: 20, color: GhazlTheme.danger),
                        ),
                      ],
                    )
                  : Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: online ? Colors.green : Colors.grey.shade400,
                      ),
                    ),
            ),
          );
        },
      ),
    );
  }

  /// إعادة تعيين كلمة مرور موظف: السيرفر بيرجّع باسورد مؤقت مرة واحدة بس.
  Future<void> _resetPassword(Map<String, dynamic> r) async {
    final user = (r['username'] ?? '').toString();
    final name = (r['name'] ?? user).toString();
    if (user.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تغيير كلمة المرور'),
        content: Text('هيتعمل باسورد مؤقت لـ$name، وكل جلساته هتتقفل. متأكد؟'),
        actions: [
          TextButton(onPressed: () => closeDialog(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => closeDialog(c, true), child: const Text('تنفيذ')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final res = await _api.post('/members/reset-password', body: {'username': user});
      final pass = (res is Map ? res['temporary_password'] : null)?.toString() ?? '';
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('الباسورد المؤقت'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SelectableText(pass.isEmpty ? 'السيرفر مارجّعش باسورد' : pass,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
              const SizedBox(height: 10),
              const Text('⚠️ الباسورد ده بيظهر مرة واحدة بس — ابعته للموظف دلوقتي، ومش هتقدر تشوفه تاني.',
                  style: TextStyle(fontSize: 11.5, color: GhazlTheme.danger, height: 1.4)),
            ],
          ),
          actions: [
            FilledButton(onPressed: () => closeDialog(c), child: const Text('تمام')),
          ],
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذّر التنفيذ: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _pendingList(List<Map<String, dynamic>> rows, bool canManage) {
    if (rows.isEmpty) {
      return const Center(child: Text('مفيش طلبات انضمام'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final r = rows[i];
        final name = (r['name'] ?? r['username'] ?? '').toString();
        final role = (r['role'] ?? '').toString();
        final note = (r['note'] ?? '').toString();
        final user = (r['username'] ?? '').toString();
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text('$user · ${deptAr[role] ?? role}', style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                if (note.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(note, style: const TextStyle(fontSize: 11)),
                ],
                if (canManage) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      FilledButton(
                        onPressed: _busy ? null : () => _act('/members/approve', user, 'تم قبول $name'),
                        child: const Text('قبول'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: _busy ? null : () => _act('/members/reject', user, 'تم رفض $name'),
                        child: const Text('رفض'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _addTab(bool canManage) {
    if (!canManage) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('إضافة الموظفين متاحة لمدير الشركة فقط.', textAlign: TextAlign.center),
        ),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.person_add_alt_1, size: 48, color: GhazlTheme.navy),
            const SizedBox(height: 12),
            const Text(
              'أضف موظف بصلاحية محددة. لو مفيش كلمة مرور، الحساب بيتعمل بدون دخول لحد ما تديله كلمة مرور من شاشة الاستعادة.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: GhazlTheme.muted),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy ? null : _openAddSheet,
              icon: const Icon(Icons.add),
              label: const Text('موظف جديد'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddMemberSheet extends ConsumerStatefulWidget {
  const _AddMemberSheet();

  @override
  ConsumerState<_AddMemberSheet> createState() => _AddMemberSheetState();
}

class _AddMemberSheetState extends ConsumerState<_AddMemberSheet> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String _role = 'production';
  bool _saving = false;

  static const _roles = ['production', 'quality', 'maintenance', 'technician', 'accounts', 'manager'];

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final user = _username.text.trim();
    if (name.isEmpty) {
      _err('اكتب اسم الموظف');
      return;
    }
    if (!RegExp(r'^[a-z0-9_.-]{3,100}$').hasMatch(user)) {
      _err('اسم المستخدم بحروف إنجليزي صغيرة وأرقام فقط (٣ حروف على الأقل)');
      return;
    }
    if (_password.text.isNotEmpty && _password.text.length < 8) {
      _err('كلمة المرور ٨ حروف على الأقل');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(apiClientProvider).post('/members', body: {
        'name': name,
        'username': user,
        'email': _email.text.trim(),
        'role': _role,
        if (_password.text.isNotEmpty) 'password': _password.text,
      });
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      _err(e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _err(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), backgroundColor: GhazlTheme.danger));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottom),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('موظف جديد', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'الاسم'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _username,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'اسم المستخدم (إنجليزي)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _email,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'البريد (اختياري)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'كلمة مرور مبدئية (اختياري)'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('الصلاحية', style: TextStyle(fontSize: 12, color: GhazlTheme.muted)),
                const SizedBox(width: 12),
                DropdownButton<String>(
                  value: _role,
                  items: _roles
                      .map((r) => DropdownMenuItem(value: r, child: Text(deptAr[r] ?? r)))
                      .toList(),
                  onChanged: (v) => setState(() => _role = v ?? _role),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('إضافة'),
            ),
          ],
        ),
      ),
    );
  }


}
