import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/access.dart';
import '../core/crash_log.dart';
import '../core/session.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/register_screen.dart';
import '../features/common/placeholder_screen.dart';
import '../features/home/home_screen.dart';
import '../features/machines/machine_detail_screen.dart';
import '../features/machines/machines_admin_screen.dart';
import '../features/machines/machines_screen.dart';
import '../features/machines/qr_labels_screen.dart';
import '../features/more/account_screen.dart';
import '../features/more/more_screen.dart';
import '../features/calc/calc_hub_screen.dart';
import '../features/calc/prod_calc_screen.dart';
import '../features/checklists/checklists_screen.dart';
import '../features/files/files_screen.dart';
import '../features/maintenance/maintenance_screen.dart';
import '../features/messages/call_screen.dart';
import '../features/messages/messages_screen.dart';
import '../features/more/assistant_screen.dart';
import '../features/more/perf_screen.dart';
import '../features/more/telegram_link_screen.dart';
import '../features/reports/daily_reports_screen.dart';
import '../features/reports/pm_report_screen.dart';
import '../features/ops/archive_screen.dart';
import '../features/ops/audit_screen.dart';
import '../features/ops/ops_notes_screen.dart';
import '../features/ops/exceptions_screen.dart';
import '../features/ops/ops_screen.dart';
import '../features/ops/review_screen.dart';
import '../features/quality/defect_check_screen.dart';
import '../features/quality/defect_refs_screen.dart';
import '../features/quality/quality_case_screen.dart';
import '../features/quality/quality_cases_screen.dart';
import '../features/quality/quality_lab_screen.dart';
import '../features/quality/lab_tools_screen.dart';
import '../features/quality/quality_screen.dart';
import '../features/settings/app_settings_screen.dart';
import '../features/settings/company_info_screen.dart';
import '../features/settings/company_settings_screen.dart';
import '../features/team/permissions_screen.dart';
import '../features/team/team_screen.dart';
import '../features/team/company_admin_screen.dart';
import '../features/stock/item_detail_screen.dart';
import '../features/stock/stock_admin_screen.dart';
import '../features/stock/stock_move_screen.dart';
import '../features/stock/stock_lots_screen.dart';
import '../features/stock/stock_screen.dart';
import 'shell.dart';

class AppRoute {
  const AppRoute(this.path, this.title);
  final String path;
  final String title;
}

/// كل شاشات تطبيق الشركات بترتيب التنقل الجديد.
const List<AppRoute> appRoutes = [
  AppRoute('/home', 'الرئيسية'),
  AppRoute('/machines', 'الماكينات'),
  AppRoute('/machines/admin', 'إدارة الماكينات'),
  AppRoute('/machines/:id', 'بطاقة الماكينة'),
  AppRoute('/maintenance/today', 'صيانات اليوم'),
  AppRoute('/maintenance/orders', 'أوامر الشغل'),
  AppRoute('/maintenance/plans', 'الصيانة الوقائية'),
  AppRoute('/maintenance/done', 'الصيانات المنتهية'),
  AppRoute('/maintenance/audit', 'سجل المراجعة'),
  AppRoute('/maintenance/qr', 'ملصقات QR'),
  AppRoute('/maintenance/calc', 'حاسبة الصيانة'),
  AppRoute('/maintenance/checklists', 'قوائم الفحص'),
  AppRoute('/stock', 'المخازن'),
  AppRoute('/stock/admin', 'إدارة المخازن'),
  AppRoute('/stock/move', 'استلام وصرف'),
  AppRoute('/stock/lots', 'لوتات المخزون والجرد'),
  AppRoute('/stock/items/:id', 'صنف'),
  AppRoute('/ops/reports', 'تقارير الورديات'),
  AppRoute('/review', 'مستني اعتمادك'),
  AppRoute('/ops/notes', 'ملاحظات التشغيل'),
  AppRoute('/ops/archive', 'أرشيف التقارير'),
  AppRoute('/ops/files', 'ملفات العمل'),
  AppRoute('/ops/exceptions', 'الحالات الاستثنائية'),
  AppRoute('/quality/cases', 'حالات الجودة'),
  AppRoute('/quality/cases/:id', 'حالة جودة'),
  AppRoute('/quality/check', 'فحص عيب'),
  AppRoute('/quality/lab', 'معمل الجودة'),
  AppRoute('/quality/lab-tools', 'أدوات المعمل'),
  AppRoute('/quality/defects', 'مرجع العيوب'),
  AppRoute('/calc/production', 'حاسبة الإنتاج'),
  AppRoute('/calc/equations', 'المعادلات'),
  AppRoute('/calc/units', 'محول الوحدات'),
  AppRoute('/calc/quality', 'حاسبة الجودة'),
  AppRoute('/team', 'الموظفون'),
  AppRoute('/team/admin', 'لوحة الشركة'),
  AppRoute('/team/permissions', 'صلاحيات الصفحات'),
  AppRoute('/messages', 'الرسايل'),
  AppRoute('/messages/:id', 'محادثة'),
  AppRoute('/call', 'مكالمة'),
  AppRoute('/assistant', 'المساعد الذكي'),
  AppRoute('/perf', 'قياس السرعة'),
  AppRoute('/reports/daily', 'التقارير'),
  AppRoute('/reports/pm', 'تقرير الصيانة الوقائية'),
  AppRoute('/settings/telegram', 'ربط تليجرام'),
  AppRoute('/reports/daily/:kind', 'تقرير يومي'),
  AppRoute('/settings/company', 'إعدادات الشركة'),
  AppRoute('/settings/company-info', 'بيانات الشركة'),
  AppRoute('/settings/account', 'حسابي'),
  AppRoute('/settings/app', 'إعدادات البرنامج'),
  AppRoute('/more', 'المزيد'),
];

final routerProvider = Provider<GoRouter>((ref) {
  // الجلسة بتتقرا في الخلفية؛ لازم الراوتر يسمع التغيير وإلا هيفضل على شاشة الدخول
  // حتى بعد ما الجلسة ترجع — وده اللي كان بيخلي التطبيق يحس إنه خرج.
  final sessionTick = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, __) => sessionTick.value++);
  ref.onDispose(sessionTick.dispose);
  final signedIn = ref.read(sessionProvider).value != null;
  return GoRouter(
    refreshListenable: sessionTick,
    initialLocation: signedIn ? '/home' : '/login',
    redirect: (context, state) {
      final session = ref.read(sessionProvider);
      // لسه بيحمّل ومفيش قيمة؟ مانحوّلش لشاشة الدخول — نستنى نتيجة /me.
      if (session.isLoading && !session.hasValue) return null;
      final me = session.value;
      final onLogin = state.matchedLocation == '/login';
      // صفحات التسجيل والدخول مفتوحة قبل الدخول (كانت بترجع للدخول فتفضل ميتة).
      final onRegister = state.matchedLocation.startsWith('/register');
      if (me == null && !onLogin && !onRegister) return '/login';
      if (me != null && onLogin) return '/home';
      // حارس الصلاحيات: أي صفحة مش مسموحة للدور بترجع للرئيسية — بيغطي
      // الديب لينك والإشعارات و QR مش القوايم بس.
      if (me != null && !onLogin && !onRegister) {
        final access = ref.read(accessProvider);
        final target = state.matchedLocation;
        if (!access.canPath(target)) {
          CrashLog.record('فتح صفحة ممنوعة: $target (الدور: ${access.role})', null, where: 'access');
          return '/home';
        }
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) =>
            LoginScreen(cleared: state.uri.queryParameters['cleared'] == '1'),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => RegisterScreen(kind: state.uri.queryParameters['kind'] ?? 'company'),
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(location: state.matchedLocation, child: child),
        routes: [
          for (final route in appRoutes)
            GoRoute(
              path: route.path,
              builder: (context, state) => switch (route.path) {
                '/home' => const HomeScreen(),
                '/machines' => MachinesScreen(initialStatus: state.uri.queryParameters['status'] ?? ''),
                '/machines/admin' => const MachinesAdminScreen(),
                '/machines/:id' => MachineDetailScreen(id: state.pathParameters['id'] ?? ''),
                '/maintenance/today' => const MaintenanceScreen(initialTab: 0),
                '/maintenance/plans' =>
                    MaintenanceScreen(initialTab: 1, initialFilter: state.uri.queryParameters['filter'] ?? ''),
                '/maintenance/orders' => const MaintenanceScreen(initialTab: 2),
                '/maintenance/done' => const MaintenanceScreen(initialTab: 3),
                '/maintenance/checklists' => const ChecklistsScreen(),
                '/maintenance/calc' => const CalcHubScreen(initialTab: 3),
                '/maintenance/qr' => const QrLabelsScreen(),
                '/stock' => StockScreen(initialFilter: state.uri.queryParameters['filter'] ?? ''),
                '/stock/admin' => const StockAdminScreen(),
                '/stock/move' => const StockMoveScreen(),
                '/stock/lots' => const StockLotsScreen(),
                '/stock/items/:id' => ItemDetailScreen(id: state.pathParameters['id'] ?? ''),
                '/ops/reports' => const OpsScreen(initialTab: 0),
                '/team/permissions' => const PermissionsScreen(),
                '/review' => const ReviewScreen(),
                '/maintenance/audit' => const AuditScreen(),
                '/assistant' => const AssistantScreen(),
                '/perf' => const PerfScreen(),
                '/settings/telegram' => const TelegramLinkScreen(),
                '/reports/daily' => const DailyReportsScreen(),
                '/reports/pm' => const PmReportScreen(),
                '/settings/company-info' => const CompanyInfoScreen(),
                '/reports/daily/:kind' => DailyReportView(
                    kind: state.pathParameters['kind'] ?? '',
                    date: state.uri.queryParameters['date'] ?? ''),
                '/ops/notes' => const OpsNotesScreen(),
                '/ops/archive' => const ArchiveScreen(),
                '/quality' => const QualityCasesScreen(),
                '/quality/lab' => const QualityLabScreen(),
                '/quality/lab-tools' => const LabToolsScreen(),
                '/quality/cases' => const QualityCasesScreen(),
                '/quality/cases/:id' => QualityCaseScreen(id: state.pathParameters['id'] ?? ''),
                '/quality/check' => const DefectCheckScreen(),
                '/quality/defects' => const DefectRefsScreen(),
                '/messages' => const MessagesScreen(),
                '/messages/:id' => ChatScreen(id: state.pathParameters['id'] ?? ''),
                '/call' => const CallScreen(),
                '/team' => const TeamScreen(),
                '/team/admin' => const CompanyAdminScreen(),
                '/settings/company' => const CompanySettingsScreen(),
                '/settings/app' => const AppSettingsScreen(),
                '/ops/files' => const WorkFilesScreen(),
                '/ops/exceptions' => const ExceptionsScreen(),
                '/calc/production' => const ProdCalcScreen(),
                '/calc/equations' => const CalcHubScreen(initialTab: 0),
                '/calc/units' => const CalcHubScreen(initialTab: 1),
                '/calc/quality' => const CalcHubScreen(initialTab: 2),
                '/more' => const MoreScreen(),
                '/settings/account' => const AccountScreen(),
                _ => PlaceholderScreen(title: route.title, route: route.path, params: state.pathParameters),
              },
            ),
        ],
      ),
    ],
  );
});
