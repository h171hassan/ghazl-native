import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/api_client.dart';
import '../../app/theme.dart';
import '../../app/version.dart';
import '../../core/prefs.dart';
import '../../core/app_reset.dart';
import '../../core/crash_log.dart';
import '../../core/push_service.dart';
import '../../core/session.dart';
import 'notifications_screen.dart';
import '../../app/ui.dart';

/// إعدادات البرنامج: الوضع الليلي، اللغة، والملف الشخصي والخروج.
class AppSettingsScreen extends ConsumerWidget {
  const AppSettingsScreen({super.key});

  Future<void> _showCrashLog(BuildContext context) async {
    final rows = await CrashLog.read();
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (c2, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.all(14),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('سجل الأخطاء', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                ),
                TextButton(
                  onPressed: () async {
                    await CrashLog.clear();
                    if (ctx.mounted) closeDialog(ctx);
                  },
                  child: const Text('مسح'),
                ),
              ],
            ),
            if (rows.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('مفيش أخطاء مسجلة — تمام', textAlign: TextAlign.center),
              )
            else
              for (final r in rows)
                Card(
                  child: ListTile(
                    dense: true,
                    title: Text('${r['type']} · ${r['where']}',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    subtitle: Text('${r['at']}\n${r['msg']}',
                        style: const TextStyle(fontSize: 11)),
                    trailing: IconButton(
                      tooltip: 'نسخ',
                      icon: const Icon(Icons.copy_all_outlined, size: 18),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(
                          text: '${r['at']} | ${r['type']} | ${r['where']}\n${r['msg']}\n${r['stack']}',
                        ));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('اتنسخ')),
                        );
                      },
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Future<void> _hardReset(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تنظيف شامل'),
        content: const Text('هيمسح الحالة المحلية القديمة (إشعارات، بادج، كاش) ويعيد تسجيل الجهاز. '
            'جلستك وبياناتك على السيرفر مش هتتأثر.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('نظّف')),
        ],
      ),
    );
    if (ok != true) return;
    await hardResetLocalState();
    await registerPush(ref.read(apiClientProvider), force: true);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('اتنضفت الحالة القديمة واتسجل الجهاز من جديد')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(prefsProvider);
    final me = ref.watch(sessionProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('إعدادات البرنامج')),
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  value: prefs.dark,
                  onChanged: (v) => ref.read(prefsProvider.notifier).setDark(v),
                  title: const Text('الوضع الليلي', style: TextStyle(fontSize: 13.5)),
                  secondary: const Icon(Icons.dark_mode_outlined),
                ),

              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.backup_outlined),
                  title: const Text('نسخة احتياطية للشركة', style: TextStyle(fontSize: 13.5)),
                  subtitle: const Text('ملف JSON بكل بيانات الشركة — للمدير فقط',
                      style: TextStyle(fontSize: 11.5)),
                  trailing: const Icon(Icons.download_outlined, size: 18),
                  onTap: () => _exportBackup(context, ref),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: Text(
                    'التثبيت: لو عندك نسخة قديمة موقّعة بمفتاح مختلف (قبل 2.0) امسحها مرة واحدة بس. '
                    'كل النسخ من 2.0 ورايح بنفس المفتاح، فبتتثبت فوق بعضها من غير مسح وبياناتك بتفضل زي ما هي.',
                    style: TextStyle(fontSize: 11.5, height: 1.5),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Text('لون التطبيق', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      for (final e in GhazlTheme.accents.entries)
                        GestureDetector(
                          onTap: () => ref.read(prefsProvider.notifier).setAccent(e.key),
                          child: Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: e.value,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: prefs.accent == e.key ? Colors.white : Colors.transparent,
                                width: 3,
                              ),
                              boxShadow: [
                                if (prefs.accent == e.key)
                                  BoxShadow(color: e.value.withValues(alpha: 0.5), blurRadius: 10, spreadRadius: 1),
                              ],
                            ),
                            child: prefs.accent == e.key
                                ? const Icon(Icons.check, color: Colors.white, size: 20)
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: GhazlTheme.navy.withValues(alpha: 0.12),
                    child: Text(
                      (me?.name.isNotEmpty ?? false) ? me!.name.substring(0, 1) : '؟',
                      style: const TextStyle(color: GhazlTheme.navy, fontWeight: FontWeight.w800),
                    ),
                  ),
                  title: Text(me?.name ?? '—', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    '${me?.email ?? ''}'
                    '${(me?.companyName ?? '').isNotEmpty ? ' · ${me!.companyName}' : ''}',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('كلمة المرور', style: TextStyle(fontSize: 13.5)),
                  trailing: const Icon(Icons.chevron_left, size: 18),
                  onTap: () => context.push('/settings/company'),
                ),
                ListTile(
                  leading: const Icon(Icons.badge_outlined),
                  title: const Text('بيانات الشركة', style: TextStyle(fontSize: 13.5)),
                  trailing: const Icon(Icons.chevron_left, size: 18),
                  onTap: () => context.push('/settings/company'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.bug_report_outlined),
                  title: const Text('سجل الأخطاء', style: TextStyle(fontSize: 13.5)),
                  subtitle: const Text('آخر الأخطاء اللي حصلت في التطبيق — ابعته لو حصلت مشكلة',
                      style: TextStyle(fontSize: 11.5)),
                  trailing: const Icon(Icons.chevron_left, size: 18),
                  onTap: () => _showCrashLog(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.cleaning_services_outlined),
                  title: const Text('تنظيف شامل وإعادة الضبط', style: TextStyle(fontSize: 13.5)),
                  subtitle: const Text('يمسح الحالة المحلية القديمة (إشعارات/بادج/كاش) ويعيد التسجيل — من غير ما يمسح جلستك',
                      style: TextStyle(fontSize: 11.5)),
                  trailing: const Icon(Icons.chevron_left, size: 18),
                  onTap: () => _hardReset(context, ref),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.notifications_active_outlined),
                  title: const Text('حالة الإشعارات', style: TextStyle(fontSize: 13.5)),
                  subtitle: const Text('هل الإشعارات مسجلة على الجهاز ده؟ وزرار إصلاح',
                      style: TextStyle(fontSize: 11.5)),
                  trailing: const Icon(Icons.chevron_left, size: 18),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.logout, color: GhazlTheme.danger),
              title: const Text('تسجيل الخروج', style: TextStyle(fontSize: 13.5, color: GhazlTheme.danger)),
              onTap: () async {
                await ref.read(sessionProvider.notifier).signOut();
                if (context.mounted) context.go('/login?cleared=1');
              },
            ),
          ),
          const SizedBox(height: 10),
          const Center(
            child: Text('Ghazl Management · نسخة $kAppVersion',
                style: TextStyle(fontSize: 10.5, color: GhazlTheme.muted)),
          ),
        ],
      ),
    );
  }

  /// تنزيل نسخة احتياطية كاملة لبيانات الشركة (GET /backup/export — للمدير).
  Future<void> _exportBackup(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final api = ref.read(apiClientProvider);
      final raw = await api.get('/backup/export');
      final txt = const JsonEncoder.withIndent(' ').convert(raw);
      final dir = await getTemporaryDirectory();
      final day = DateTime.now().toIso8601String().split('T').first;
      final f = File('${dir.path}/ghazl-backup-$day.json');
      await f.writeAsString(txt);
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], text: 'نسخة احتياطية'));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذر التصدير: $e')));
    }
  }
}
