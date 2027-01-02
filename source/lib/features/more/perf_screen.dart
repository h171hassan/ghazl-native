import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/perf.dart';

/// قياس السرعة: أبأطأ الطلبات على السيرفر بالمتوسط وأقصى مدة، وآخر الطلبات.
class PerfScreen extends StatefulWidget {
  const PerfScreen({super.key});

  @override
  State<PerfScreen> createState() => _PerfScreenState();
}

class _PerfScreenState extends State<PerfScreen> {
  @override
  void initState() {
    super.initState();
    Perf.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final slow = Perf.slowest(limit: 20);
    final recent = Perf.recent.take(30).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('قياس السرعة'),
        actions: [
          IconButton(
            tooltip: 'مسح القياسات',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              await Perf.clear();
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
      backgroundColor: GhazlTheme.bg,
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const GhazlCard(
            child: Text(
              'الأرقام دي بتتجمع من التطبيق نفسه: كل طلب للسيرفر بيتقاس بالمللي ثانية. '
              'استخدم البرنامج عادي وبعدين ارجع هنا تشوف أبطأ الطلبات.',
              style: TextStyle(fontSize: 11.5, color: GhazlTheme.muted, height: 1.5),
            ),
          ),
          const SizedBox(height: 10),
          GhazlCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('أبطأ الطلبات (متوسط)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: GhazlTheme.navy)),
                const SizedBox(height: 8),
                if (slow.isEmpty)
                  const Text('لسه مفيش قياسات — استخدم البرنامج شوية وبعدين ارجع.',
                      style: TextStyle(fontSize: 12, color: GhazlTheme.muted))
                else
                  for (final r in slow)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(r.path,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5)),
                          ),
                          const SizedBox(width: 6),
                          Text('${r.avgMs} م.ث · أقصى ${r.maxMs} · ${r.count}×',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: r.avgMs > 1500
                                    ? GhazlTheme.danger
                                    : r.avgMs > 700
                                        ? const Color(0xFFB45309)
                                        : const Color(0xFF15803D),
                              )),
                        ],
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          GhazlCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('آخر الطلبات',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: GhazlTheme.navy)),
                const SizedBox(height: 8),
                if (recent.isEmpty)
                  const Text('مفيش', style: TextStyle(fontSize: 12, color: GhazlTheme.muted))
                else
                  for (final r in recent)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text('${r['path']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11)),
                          ),
                          Text('${r['ms']} م.ث', style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                        ],
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}
