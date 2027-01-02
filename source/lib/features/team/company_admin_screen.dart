import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/time_fmt.dart';

/// لوحة الشركة للمدير: إحصائيات الشركة، قايمة الفريق، والدعوات —
/// كلها قراءة فقط من مسارات /owner بشركة المستخدم نفسه.
class CompanyAdminScreen extends ConsumerStatefulWidget {
  const CompanyAdminScreen({super.key});

  @override
  ConsumerState<CompanyAdminScreen> createState() => _CompanyAdminScreenState();
}

class _CompanyAdminScreenState extends ConsumerState<CompanyAdminScreen> {
  late Future<_AdminData> _future;
  String _busyUser = '';
  String _co = '';
  List<Map<String, dynamic>> _companies = const [];

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  ApiClient get _api => ref.read(apiClientProvider);

  /// معرّف شركة المستخدم: الجلسة، ثم /me/company، ثم /me.
  Future<String> _resolveCo() async {
    if (_co.isNotEmpty) return _co;
    final me = ref.read(sessionProvider).value;
    if (me != null && me.companyId.isNotEmpty) {
      _co = me.companyId;
      return _co;
    }
    List<Map<String, dynamic>> listOf(Object? v) =>
        (v as List? ?? const []).whereType<Map<String, dynamic>>().toList();
    try {
      final j = await _api.get('/me/company');
      if (j is Map) {
        final list = listOf(j['companies']);
        if (list.isNotEmpty) _companies = list;
        final id = (j['company_id'] ?? (list.isNotEmpty ? list.first['id'] : '')).toString();
        if (id.isNotEmpty) {
          _co = id;
          return _co;
        }
      }
    } catch (_) {}
    try {
      final j = await _api.get('/me');
      if (j is Map) {
        final list = listOf(j['companies']);
        if (list.isNotEmpty) _companies = list;
        final id = (j['company_id'] ?? (list.isNotEmpty ? list.first['id'] : '')).toString();
        if (id.isNotEmpty) {
          _co = id;
          return _co;
        }
      }
    } catch (_) {}
    return '';
  }

  /// تعطيل/تفعيل عضو: `POST /owner/members/<username>/status` ببودي `{"active": bool}`.
  /// بيرجع رسالة الفشل (من السيرفر) أو null لو نجح.
  Future<String?> _setMemberStatus(String username, bool enable) async {
    final co = await _resolveCo();
    try {
      final j = await _api.post(
        '/owner/members/$username/status',
        body: {
          'active': enable,
          if (co.isNotEmpty) 'company_id': co,
        },
      );
      if (j is Map && j['ok'] == false) {
        final m = (j['message'] ?? '').toString().trim();
        return m.isEmpty ? 'تعذر تغيير حالة العضو' : m;
      }
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<_AdminData> _load() async {
    final co = await _resolveCo();
    if (co.isEmpty) {
      throw ApiException(message: 'مش قادر أحدد شركتك — اضغط تحديث، ولو المشكلة فضلت كلّم مالك الشركة');
    }
    final results = await Future.wait([
      _api.get('/owner/companies/stats'),
      _api.get('/owner/members', query: {'co': co}),
      _api.get('/owner/invites', query: {'co': co}),
    ]);
    final statsRaw = results[0];
    final stats = (statsRaw is Map && statsRaw['companies'] is List)
        ? ((statsRaw['companies'] as List).isNotEmpty
            ? (statsRaw['companies'] as List).first as Map
            : const {})
        : (statsRaw is Map ? statsRaw : const {});
    final membersRaw = results[1];
    final members = ((membersRaw is Map ? membersRaw['members'] : membersRaw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final invites = (results[2] as List? ?? const []).whereType<Map<String, dynamic>>().toList();
    return _AdminData(stats: stats.cast<String, dynamic>(), members: members, invites: invites);
  }

  void _reload() => setState(() => _future = _load());

  int _n(Object? v) => int.tryParse('${v ?? 0}') ?? 0;

  static const _roles = <String, String>{
    'manager': 'مدير',
    'technician': 'فني',
    'production': 'إنتاج',
    'quality': 'جودة',
    'maintenance': 'صيانة',
    'accounts': 'حسابات',
  };

  String _role(String r) => _roles[r] ?? r;

  String _when(String raw) => fmtDayHM(raw);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GhazlTheme.bg,
      appBar: AppBar(
        title: const Text('لوحة الشركة'),
        actions: [IconButton(onPressed: _reload, icon: const Icon(Icons.refresh))],
      ),
      body: FutureBuilder<_AdminData>(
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
          final d = snap.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
            children: [
              if (_companies.length > 1) ...[
                GhazlCard(
                  child: Row(children: [
                    const Icon(Icons.apartment_rounded, size: 18, color: GhazlTheme.navy),
                    const SizedBox(width: 8),
                    const Text('الشركة:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _co.isEmpty ? null : _co,
                          isExpanded: true,
                          items: [
                            for (final c in _companies)
                              DropdownMenuItem(
                                value: '${c['id'] ?? ''}',
                                child: Text('${c['name'] ?? c['id'] ?? ''}', style: const TextStyle(fontSize: 13)),
                              ),
                          ],
                          onChanged: (v) {
                            if (v == null || v == _co) return;
                            setState(() {
                              _co = v;
                              _future = _load();
                            });
                          },
                        ),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
              ],
              GhazlCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('إحصائيات الشركة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                    const SizedBox(height: 10),
                    Row(children: [
                      _stat('${_n(d.stats['members'])}', 'أعضاء'),
                      _stat('${_n(d.stats['pending_members'])}', 'معلّقين'),
                      _stat('${_n(d.stats['machines'])}', 'ماكينات'),
                      _stat('${_n(d.stats['reports'])}', 'تقارير'),
                    ]),
                    if ('${d.stats['last_report_at'] ?? ''}'.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text('آخر تقرير: ${_when('${d.stats['last_report_at']}')}',
                          style: TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SectionTitle('الفريق (${d.members.length})'),
              GhazlCard(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Column(
                  children: [
                    if (d.members.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: Text('مفيش أعضاء', style: TextStyle(fontSize: 12.5, color: GhazlTheme.muted)),
                      ),
                    for (final m in d.members) _memberTile(m),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SectionTitle('الدعوات (${d.invites.length})'),
              GhazlCard(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Column(
                  children: [
                    if (d.invites.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: Text('مفيش دعوات', style: TextStyle(fontSize: 12.5, color: GhazlTheme.muted)),
                      ),
                    for (final i in d.invites)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                        dense: true,
                        title: Text(
                          '${i['email'] ?? ''}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${_role('${i['role'] ?? ''}')} · ${_inviteStatus('${i['status'] ?? ''}')}',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'المدير يقدر يعطّل/يفعّل الموظفين على شركته. تغيير الأدوار والدعوات والحذف للمالك فقط.',
                style: TextStyle(fontSize: 11.5, color: GhazlTheme.muted, height: 1.6),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _memberTile(Map<String, dynamic> m) {
    final me = ref.read(sessionProvider).value;
    final username = '${m['username'] ?? ''}';
    final status = '${m['status'] ?? ''}';
    final active = status == 'active';
    final isSelf = me != null && me.username == username;
    final isOwner = '${m['role'] ?? ''}' == 'owner' || m['is_owner'] == true;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      dense: true,
      title: Text(
        '${(m['name'] ?? username)}',
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
      ),
      subtitle: Text(
        '${m['email'] ?? username} · ${_role('${m['role'] ?? ''}')} · ${active ? 'فعّال' : status == 'pending' ? 'معلّق' : 'موقوف'}',
        style: const TextStyle(fontSize: 11),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: (isSelf || isOwner || status == 'pending')
          ? ('${m['last_seen_at'] ?? ''}'.isEmpty
              ? null
              : Text(_when('${m['last_seen_at']}'), style: TextStyle(fontSize: 10.5, color: GhazlTheme.muted)))
          : TextButton(
              onPressed: _busyUser == username ? null : () => _toggleMember(username, active),
              style: TextButton.styleFrom(
                foregroundColor: active ? GhazlTheme.danger : const Color(0xFF15803D),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: _busyUser == username
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(active ? 'تعطيل' : 'تفعيل', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
            ),
    );
  }

  Future<void> _toggleMember(String username, bool currentlyActive) async {
    final enable = !currentlyActive;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(enable ? 'تفعيل «$username»' : 'تعطيل «$username»'),
        content: Text(
          enable
              ? 'الحساب هيرجع شغال ويقدر يدخل التطبيق تاني.'
              : 'حساب الموظف هيتقفل ومش هيقدر يدخل التطبيق، وأي جهاز مسجّل بيه هيخرج. تقدر ترجّعه في أي وقت بـ«تفعيل».',
          style: const TextStyle(fontSize: 13, height: 1.6),
        ),
        actions: [
          TextButton(onPressed: () => closeDialog(c, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => closeDialog(c, true),
            style: FilledButton.styleFrom(backgroundColor: enable ? const Color(0xFF15803D) : GhazlTheme.danger),
            child: Text(enable ? 'تفعيل' : 'تعطيل'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busyUser = username);
    final err = await _setMemberStatus(username, enable);
    if (!mounted) return;
    setState(() => _busyUser = '');
    if (err == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(enable ? 'تم تفعيل «$username»' : 'تم تعطيل «$username»'),
        backgroundColor: const Color(0xFF15803D),
      ));
      _reload();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: GhazlTheme.danger),
      );
    }
  }

  String _inviteStatus(String s) => switch (s) {
        'open' => 'مفتوحة',
        'used' => 'استُخدمت',
        'revoked' => 'ملغاة',
        'expired' => 'منتهية',
        _ => s,
      };

  Widget _stat(String value, String label) => Expanded(
        child: Column(children: [
          Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          Text(label, style: TextStyle(fontSize: 10.5, color: GhazlTheme.muted)),
        ]),
      );
}

class _AdminData {
  _AdminData({required this.stats, required this.members, required this.invites});
  final Map<String, dynamic> stats;
  final List<Map<String, dynamic>> members;
  final List<Map<String, dynamic>> invites;
}
