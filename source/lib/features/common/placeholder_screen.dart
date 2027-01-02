import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// شاشة مؤقتة للشاشات اللي لسه بتتبني. بتعرض عنوانها والمسار اللي هتقرأ منه،
/// عشان التنقل يبقى كامل من أول يوم.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key, required this.title, required this.route, this.params = const {}});

  final String title;
  final String route;
  final Map<String, String> params;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.construction, size: 40, color: GhazlTheme.muted),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(route, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 12, color: GhazlTheme.muted)),
            if (params.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(params.entries.map((e) => '${e.key}=${e.value}').join(' · '), style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
            ],
          ],
        ),
      ),
    );
  }
}
