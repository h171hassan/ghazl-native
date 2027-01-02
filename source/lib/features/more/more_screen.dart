import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/access.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../common/company_logo.dart';

class _MoreItem {
  const _MoreItem(this.path, this.title, this.subtitle, this.icon);
  final String path;
  final String title;
  final String subtitle;
  final IconData icon;
}

class _MoreGroup {
  const _MoreGroup(this.title, this.items);
  final String title;
  final List<_MoreItem> items;
}

/// «المزيد»: كل الأقسام في شبكة كروت ٣ في الصف مجمّعة بعناوين.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  static const _groups = <_MoreGroup>[
    _MoreGroup('الجودة', [
      _MoreItem('/quality/check', 'فحص عيب', 'تشخيص', Icons.science_outlined),
      _MoreItem('/quality/lab', 'معمل الجودة', 'النتائج', Icons.shield_outlined),
      _MoreItem('/quality/lab-tools', 'أدوات المعمل', 'مقاومة/برم/نمرة', Icons.biotech_outlined),
      _MoreItem('/maintenance/checklists', 'قوائم الفحص', 'قوائم', Icons.checklist_rtl),
      _MoreItem('/quality/defects', 'مرجع العيوب', 'المرجع', Icons.sell_outlined),
      _MoreItem('/quality/cases', 'حالة جودة', 'متابعة', Icons.assignment_outlined),
    ]),
    _MoreGroup('التشغيل', [
      _MoreItem('/ops/reports', 'تقارير الورديات', 'التقارير', Icons.assignment_outlined),
      _MoreItem('/ops/notes', 'ملاحظات التشغيل', 'الملاحظات', Icons.note_alt_outlined),
      _MoreItem('/ops/exceptions', 'الحالات الاستثنائية', 'الفني', Icons.report_gmailerrorred_outlined),
      _MoreItem('/ops/archive', 'أرشيف التقارير', 'الأرشيف', Icons.folder_open_outlined),
      _MoreItem('/ops/files', 'ملفات العمل', 'الملفات', Icons.folder_shared_outlined),
    ]),
    _MoreGroup('المخازن', [
      _MoreItem('/stock', 'المخازن', 'الأرصدة', Icons.inventory_2_outlined),
      _MoreItem('/stock/lots', 'لوتات المخزون', 'الحجر والجرد', Icons.qr_code_2_outlined),
      _MoreItem('/stock/move', 'استلام وصرف', 'حركة', Icons.swap_horiz),
      _MoreItem('/stock/admin', 'إدارة المخازن', 'إنشاء', Icons.tune),
    ]),
    _MoreGroup('الحاسبات', [
      _MoreItem('/calc/production', 'حاسبة إنتاج الغزل', 'الغزل', Icons.calculate_outlined),
      _MoreItem('/calc/equations', 'المعادلات', 'معادلات', Icons.calculate_outlined),
      _MoreItem('/calc/units', 'محول الوحدات', 'تحويل', Icons.calculate_outlined),
      _MoreItem('/calc/quality', 'حاسبة الجودة', 'جودة', Icons.calculate_outlined),
      _MoreItem('/maintenance/calc', 'حاسبة الصيانة', 'صيانة', Icons.calculate_outlined),
    ]),
    _MoreGroup('الفريق والإدارة', [
      _MoreItem('/team', 'الموظفون', 'الفريق', Icons.people_outline),
      _MoreItem('/assistant', 'المساعد الذكي', 'أسئلة', Icons.auto_awesome_outlined),
      _MoreItem('/perf', 'قياس السرعة', 'أداء', Icons.speed_outlined),
      _MoreItem('/reports/daily', 'التقارير', 'يومية', Icons.assessment_outlined),
      _MoreItem('/settings/telegram', 'ربط تليجرام', 'تنبيهات', Icons.send_outlined),
      _MoreItem('/settings/company-info', 'بيانات الشركة', 'للقراءة', Icons.badge_outlined),
      _MoreItem('/settings/company', 'إعدادات الشركة', 'الشركة', Icons.apartment_outlined),
      _MoreItem('/settings/account', 'حسابي', 'حسابك', Icons.person_outline),
      _MoreItem('/settings/app', 'إعدادات البرنامج', 'الإعدادات', Icons.assignment_outlined),
    ]),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // الصفحات اللي مش مسموحة للدور بتتشال من الشاشة خالص — مش تظهر مقفولة.
    final access = ref.watch(accessProvider);
    final groups = [
      for (final g in _groups)
        _MoreGroup(g.title, g.items.where((it) => access.canPath(it.path)).toList()),
    ].where((g) => g.items.isNotEmpty).toList();
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('المزيد'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(18),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.only(right: 16, left: 16, bottom: 10),
              child: Text(
                'كل شاشات البرنامج',
                style: TextStyle(fontSize: 12, color: Theme.of(context).textTheme.bodySmall?.color),
              ),
            ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
            child: CompanyHeader(subtitle: 'المزيد'),
          ),
          for (final g in groups) ...[
            SectionTitle(g.title),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.92,
              children: [
                for (final it in g.items)
                  GridTileCard(
                    icon: it.icon,
                    title: it.title,
                    subtitle: it.subtitle,
                    onTap: () => context.push(it.path),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Center(
            child: Text(
              'إدارة شركات الغزل',
              style: TextStyle(fontSize: 10.5, color: Theme.of(context).textTheme.bodySmall?.color),
            ),
          ),
        ],
      ),
    );
  }
}
