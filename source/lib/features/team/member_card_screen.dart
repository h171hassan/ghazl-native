import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/session.dart';
import '../../core/time_fmt.dart';

/// كارت الموظف: بياناته الكاملة زي ما السيرفر رجّعها للمدير.
/// كل حقل بيتقرا بأكتر من اسم محتمل، ولو مش موجود بنقول «غير متاح» بدل ما نخترع.
class MemberCardScreen extends ConsumerWidget {
  const MemberCardScreen({super.key, required this.member, this.canManage = false});

  final Map<String, dynamic> member;
  final bool canManage;

  static const _deptAr = {
    'manager': 'الإدارة',
    'production': 'الإنتاج',
    'quality': 'الجودة',
    'maintenance': 'الصيانة',
    'technician': 'الفنيين',
    'accounts': 'الحسابات',
    'owner': 'المالك',
  };

  static const _rolePerms = {
    'owner': 'كل الصلاحيات: الشركات، الأعضاء، التقارير، المالية، الإعدادات',
    'manager': 'إدارة الفرع: الأعضاء، الماكينات، المخزون، الجودة، الصيانة، التقارير، سجل النشاط',
    'production': 'الإنتاج: تقارير الورديات، المخزون (صرف/استلام)، الملفات',
    'quality': 'الجودة: حالات الجودة، المعمل، الباركود، الملفات',
    'maintenance': 'الصيانة: أوامر الشغل، الصيانة الوقائية، الماكينات، الملفات',
    'technician': 'الفنيين: أوامر الشغل المسندة، الباركود',
    'accounts': 'الحسابات: المخزون والتقارير المالية المسموحة',
  };

  String _v(List<String> keys) {
    for (final k in keys) {
      final v = member[k];
      if (v != null && v.toString().trim().isNotEmpty) return v.toString().trim();
    }
    return '';
  }

  String _date(String iso) => iso.isEmpty ? '' : fmtDateTime(iso);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = _v(['name', 'full_name', 'username']);
    final username = _v(['username', 'user']);
    final role = _v(['role', 'department']);
    final status = _v(['status', 'membership_status']);
    final email = _v(['email', 'mail']);
    final phone = _v(['phone', 'mobile', 'mobile_number', 'phone_number', 'whatsapp']);
    // اسم الشركة: من رد الفريق لو موجود، وإلا اسم الشركة الحالية من الجلسة —
    // عشان الكارت ما يفضلش «غير متاح» وهو عضو في شركة معروفة.
    var company = _v(['company_name', 'company', 'companyName']);
    if (company.isEmpty) company = (ref.watch(sessionProvider).value?.companyName ?? '').trim();
    // تاريخ الإضافة: joined_at هو الصح، وبعده created_at كـfallback للبيانات القديمة.
    final joined = _date(_v(['joined_at', 'added_at', 'created_at', 'requested_at']));
    final lastSeen = _date(_v(['last_seen', 'last_login', 'last_seen_at']));
    final online = member['online'] == true;
    final active = status.isEmpty ? true : !(status == 'departed' || status == 'disabled' || status == 'inactive');

    Widget row(String label, String value, {bool bad = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 110,
                child: Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ),
              Expanded(
                child: Text(
                  value.isEmpty ? 'غير متاح' : value,
                  style: TextStyle(
                    fontSize: 13,
                    color: value.isEmpty ? Colors.grey : (bad ? GhazlTheme.danger : null),
                    fontWeight: value.isEmpty ? FontWeight.normal : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(name.isEmpty ? 'كارت موظف' : name)),
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          GhazlCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: GhazlTheme.navy.withValues(alpha: 0.12),
                      child: Text(
                        name.isEmpty ? '?' : name.substring(0, 1),
                        style: const TextStyle(color: GhazlTheme.navy, fontWeight: FontWeight.w800, fontSize: 20),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name.isEmpty ? '—' : name,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text(
                            [
                              _deptAr[role] ?? (role.isEmpty ? '—' : role),
                              if (online) 'متصل الآن',
                            ].join(' · '),
                            style: const TextStyle(fontSize: 12, color: GhazlTheme.muted),
                          ),
                        ],
                      ),
                    ),
                    StatusPill(active ? 'مفعّل' : 'موقوف',
                        color: active ? GhazlTheme.navy : GhazlTheme.danger),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          GhazlCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('البيانات', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                row('الاسم', name),
                row('اسم المستخدم', username),
                row('الإيميل', email),
                row('الموبايل', phone),
                row('الدور / القسم', _deptAr[role] ?? role),
                row('الحالة', status.isEmpty ? 'مفعّل' : status),
                row('الشركة', company),
                row('تاريخ الإضافة', joined),
                row('آخر ظهور', lastSeen),
              ],
            ),
          ),
          const SizedBox(height: 10),
          GhazlCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('الصلاحيات', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(
                  _rolePerms[role] ?? 'حسب الدور: ${_deptAr[role] ?? role}',
                  style: const TextStyle(fontSize: 12.5, height: 1.6),
                ),
                if (!canManage) ...[
                  const SizedBox(height: 8),
                  const Text('البيانات الكاملة والإجراءات تظهر للمدير فقط.',
                      style: TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
