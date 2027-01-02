import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../app/version.dart';
import '../../core/app_update.dart';

/// شاشة إجبارية: مفيش استخدام للتطبيق قبل التحديث لآخر إصدار.
class UpdateScreen extends ConsumerWidget {
  const UpdateScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(appUpdateProvider);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.system_update_alt, size: 72, color: GhazlTheme.navy),
                const SizedBox(height: 18),
                const Text('لازم تحدّث التطبيق',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(
                  'فيه نسخة أحدث (${st.latest}) — النسخة اللي عندك ($kAppVersion) بقت قديمة. '
                  'حدّث التطبيق عشان تشتغل بالإعدادات والصلاحيات الصح.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, height: 1.7),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: GhazlTheme.navy,
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: () async {
                    final uri = Uri.tryParse(st.url);
                    if (uri == null) return;
                    try {
                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                    } catch (_) {}
                  },
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('نزّل النسخة الجديدة'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => ref.read(appUpdateProvider.notifier).check(),
                  child: const Text('تحقّقت من التحديث — جرّب تاني'),
                ),
                const SizedBox(height: 18),
                Text('نسخة التطبيق: $kAppVersion',
                    style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
