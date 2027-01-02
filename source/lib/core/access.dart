import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'session.dart';

/// كتالوج صفحات التطبيق — نفس المفاتيح اللي على السيرفر (permissions/catalog).
/// أي صفحة مش في الكتالوج بتتعامل كمسموحة (عشان ما نقفلش حاجة بالغلط).
class PageSpec {
  const PageSpec(this.key, this.labelAr, {this.managerOnly = false});
  final String key;
  final String labelAr;
  final bool managerOnly;
}

const pageCatalog = <PageSpec>[
  PageSpec('home', 'الرئيسية'),
  PageSpec('machines', 'الماكينات'),
  PageSpec('machines_admin', 'إدارة الماكينات', managerOnly: true),
  PageSpec('machine_card', 'بطاقة الماكينة'),
  PageSpec('maint_today', 'صيانات اليوم'),
  PageSpec('maint_orders', 'أوامر الشغل'),
  PageSpec('maint_plans', 'الصيانة الوقائية'),
  PageSpec('maint_done', 'الصيانات المنتهية'),
  PageSpec('maint_audit', 'سجل المراجعة', managerOnly: true),
  PageSpec('maint_qr', 'ملصقات QR'),
  PageSpec('maint_calc', 'حاسبة الصيانة'),
  PageSpec('maint_checklists', 'قوائم الفحص'),
  PageSpec('stock', 'المخازن'),
  PageSpec('stock_admin', 'إدارة المخازن', managerOnly: true),
  PageSpec('stock_move', 'استلام وصرف'),
  PageSpec('stock_lots', 'لوتات المخزون والجرد'),
  PageSpec('ops_reports', 'تقارير الورديات'),
  PageSpec('ops_notes', 'ملاحظات التشغيل'),
  PageSpec('ops_archive', 'أرشيف التقارير'),
  PageSpec('ops_files', 'ملفات العمل'),
  PageSpec('ops_exceptions', 'الحالات الاستثنائية'),
  PageSpec('review', 'مستني اعتمادك', managerOnly: true),
  PageSpec('quality_cases', 'حالات الجودة'),
  PageSpec('quality_check', 'فحص عيب'),
  PageSpec('quality_lab', 'معمل الجودة'),
  PageSpec('quality_lab_tools', 'أدوات المعمل'),
  PageSpec('quality_defects', 'مرجع العيوب'),
  PageSpec('calc_production', 'حاسبة الإنتاج'),
  PageSpec('calc_equations', 'المعادلات'),
  PageSpec('calc_units', 'محول الوحدات'),
  PageSpec('calc_quality', 'حاسبة الجودة'),
  PageSpec('team', 'الموظفون', managerOnly: true),
  PageSpec('company_admin', 'لوحة الشركة', managerOnly: true),
  PageSpec('reports_daily', 'التقارير اليومية', managerOnly: true),
  PageSpec('reports_pm', 'تقرير الصيانة الوقائية'),
  PageSpec('company_info', 'بيانات الشركة'),
  PageSpec('settings_company', 'إعدادات الشركة', managerOnly: true),
  PageSpec('settings_telegram', 'ربط تليجرام'),
  PageSpec('settings_account', 'حسابي'),
  PageSpec('settings_app', 'إعدادات البرنامج'),
  PageSpec('messages', 'الرسايل'),
  PageSpec('call', 'المكالمات'),
  PageSpec('assistant', 'المساعد الذكي'),
  PageSpec('perf', 'قياس السرعة', managerOnly: true),
  PageSpec('more', 'المزيد'),
];

/// مفاتيح التطبيق هو اللي بيقررها (مش بنورّث manager_only من السيرفر):
/// ربط تليجرام بقى متاح لكل الموظفين بقرار المستخدم، لحد ما السيرفر يطابق.
const locallyGoverned = <String>{'settings_telegram'};

/// مفاتيح مضمونة للكل مهما كان الدور (تواصل + حساب شخصي).
const alwaysAllowed = <String>{
  'home',
  'messages',
  'call',
  'assistant',
  'settings_telegram', 'company_info', 'settings_account',
  'settings_app',
  'more',
};

/// الافتراضي لكل دور — السيرفر لو رجّع `permissions` بتستخدم هي بدل ده.
const roleDefaults = <String, List<String>>{
  'manager': ['*'],
  'maintenance': [
    'home', 'machines', 'machine_card', 'maint_today', 'maint_orders', 'maint_plans', 'maint_done',
    'maint_qr', 'maint_calc', 'maint_checklists', 'stock', 'stock_move', 'stock_lots', 'ops_reports',
    'ops_notes', 'ops_exceptions', 'ops_files', 'reports_pm', 'calc_production', 'calc_equations',
    'calc_units', 'messages', 'call', 'assistant', 'company_info', 'settings_telegram', 'settings_account', 'settings_app', 'more',
  ],
  'technician': [
    'home', 'machines', 'machine_card', 'maint_today', 'maint_plans', 'maint_done', 'maint_calc',
    'maint_checklists', 'stock', 'stock_lots', 'ops_reports', 'ops_notes', 'ops_files', 'reports_pm',
    'calc_production', 'calc_equations', 'calc_units', 'messages', 'call', 'assistant',
    'settings_telegram', 'company_info', 'settings_account', 'settings_app', 'more',
  ],
  'production': [
    'home', 'machines', 'machine_card', 'maint_today', 'maint_plans', 'ops_reports', 'ops_notes',
    'ops_files', 'calc_production', 'calc_equations', 'calc_units', 'messages', 'call', 'assistant',
    'settings_telegram', 'company_info', 'settings_account', 'settings_app', 'more',
  ],
  'quality': [
    'home', 'machines', 'machine_card', 'quality_cases', 'quality_check', 'quality_lab',
    'quality_lab_tools', 'quality_defects', 'ops_reports', 'ops_files', 'calc_quality', 'calc_units',
    'messages', 'call', 'assistant', 'company_info', 'settings_telegram', 'settings_account', 'settings_app', 'more',
  ],
  'accounts': [
    'home', 'stock', 'stock_lots', 'ops_archive', 'ops_files', 'reports_pm', 'messages', 'call',
    'assistant', 'company_info', 'settings_telegram', 'settings_account', 'settings_app', 'more',
  ],
  'stores': [
    'home', 'stock', 'stock_move', 'stock_lots', 'ops_files', 'ops_reports', 'calc_units', 'messages',
    'call', 'assistant', 'company_info', 'settings_telegram', 'settings_account', 'settings_app', 'more',
  ],
};

/// الدور الافتراضي لو السيرفر رجّع دور مش معروف.
const fallbackRole = 'stores';

const roleAr = <String, String>{
  'manager': 'مدير',
  'technician': 'فني',
  'production': 'تشغيل',
  'quality': 'جودة',
  'maintenance': 'صيانة',
  'accounts': 'حسابات',
  'stores': 'مخازن',
};

PageSpec? pageSpec(String key) {
  for (final p in pageCatalog) {
    if (p.key == key) return p;
  }
  return null;
}

/// مسارات ثابتة → مفتاح الصفحة.
const _exactPaths = <String, String>{
  '/home': 'home',
  '/machines': 'machines',
  '/machines/admin': 'machines_admin',
  '/maintenance/today': 'maint_today',
  '/maintenance/orders': 'maint_orders',
  '/maintenance/plans': 'maint_plans',
  '/maintenance/done': 'maint_done',
  '/maintenance/audit': 'maint_audit',
  '/maintenance/qr': 'maint_qr',
  '/maintenance/calc': 'maint_calc',
  '/maintenance/checklists': 'maint_checklists',
  '/stock': 'stock',
  '/stock/admin': 'stock_admin',
  '/stock/move': 'stock_move',
  '/stock/lots': 'stock_lots',
  '/ops/reports': 'ops_reports',
  '/ops/notes': 'ops_notes',
  '/ops/archive': 'ops_archive',
  '/ops/files': 'ops_files',
  '/ops/exceptions': 'ops_exceptions',
  '/review': 'review',
  '/quality/cases': 'quality_cases',
  '/quality/check': 'quality_check',
  '/quality/lab': 'quality_lab',
  '/quality/lab-tools': 'quality_lab_tools',
  '/quality/defects': 'quality_defects',
  '/calc/production': 'calc_production',
  '/calc/equations': 'calc_equations',
  '/calc/units': 'calc_units',
  '/calc/quality': 'calc_quality',
  '/team': 'team',
  '/team/admin': 'company_admin',
  '/team/permissions': 'team',
  '/messages': 'messages',
  '/call': 'call',
  '/assistant': 'assistant',
  '/perf': 'perf',
  '/reports/daily': 'reports_daily',
  '/reports/pm': 'reports_pm',
  '/settings/telegram': 'settings_telegram',
  '/settings/company': 'settings_company',
  '/settings/company-info': 'company_info',
  '/settings/account': 'settings_account',
  '/settings/app': 'settings_app',
  '/more': 'more',
};

/// مفتاح الصفحة من مسار التطبيق. فاضي = مسار مش خاضع للصلاحيات (زي /login).
String pageKeyForPath(String location) {
  final p = location.split('?').first;
  final exact = _exactPaths[p];
  if (exact != null) return exact;
  if (p.startsWith('/machines/')) return 'machine_card';
  if (p.startsWith('/messages/')) return 'messages';
  if (p.startsWith('/quality/cases/')) return 'quality_cases';
  if (p.startsWith('/reports/daily/')) return 'reports_daily';
  if (p.startsWith('/team/')) return 'team';
  if (p.startsWith('/stock/items/')) return 'stock';
  return '';
}

/// نتيجة الصلاحيات لحساب واحد.
class Access {
  Access({required this.role, required Set<String> allowed, required this.fromServer})
      : _allowed = {...allowed, ...alwaysAllowed};

  final String role;
  final bool fromServer;
  final Set<String> _allowed;

  bool get isManager => role == 'manager';

  bool can(String key) {
    if (key.isEmpty) return true;
    if (isManager) return true;
    final spec = pageSpec(key);
    // صفحات المدير ما بتتفكش لأي حد مهما كان الاستثناء.
    if (spec != null && spec.managerOnly) return false;
    return _allowed.contains(key);
  }

  bool canPath(String location) => can(pageKeyForPath(location));

  static Access fromMe(Me? me) {
    final role = (me?.role ?? '').trim();
    final known = role.isNotEmpty && roleDefaults.containsKey(role);
    final effRole = known ? role : (role.isEmpty ? '' : fallbackRole);
    if (effRole == 'manager') {
      return Access(role: 'manager', allowed: const <String>{}, fromServer: me?.hasServerPermissions ?? false);
    }
    final server = me?.permissions;
    if (server != null && server.isNotEmpty) {
      return Access(
        role: effRole.isEmpty ? fallbackRole : effRole,
        allowed: {
          for (final e in server.entries)
            if (e.value) e.key,
          // المفاتيح المحلية بتغلب رد السيرفر (زي ربط تليجرام لكل الموظفين).
          ...locallyGoverned,
        },
        fromServer: true,
      );
    }
    final base = roleDefaults[effRole.isEmpty ? fallbackRole : effRole] ?? roleDefaults[fallbackRole]!;
    return Access(role: effRole.isEmpty ? fallbackRole : effRole, allowed: base.toSet(), fromServer: false);
  }
}

final accessProvider = Provider<Access>((ref) {
  final me = ref.watch(sessionProvider).value;
  return Access.fromMe(me);
});
