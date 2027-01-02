import 'package:flutter/material.dart';

import 'theme.dart';

/// كارت أبيض بحواف دائرية وظل خفيف.
class GhazlCard extends StatelessWidget {
  const GhazlCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.onTap});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color ?? GhazlTheme.surface,
        borderRadius: BorderRadius.circular(GhazlTheme.radius),
        border: Border.all(color: Theme.of(context).dividerTheme.color ?? GhazlTheme.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.035),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
    if (onTap == null) return card;
    return InkWell(borderRadius: BorderRadius.circular(GhazlTheme.radius), onTap: onTap, child: card);
  }
}

/// مربع أيقونة ملوّن.
class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.icon, this.color, this.size = 44, this.bg});
  final IconData icon;
  final Color? color;
  final double size;
  final Color? bg;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg ?? c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(icon, size: size * 0.5, color: c),
    );
  }
}

/// عنوان قسم في القوائم والشبكات.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action});
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Row(
        children: [
          Text(
            text,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: Theme.of(context).textTheme.bodySmall?.color ?? GhazlTheme.muted,
            ),
          ),
          const Spacer(),
          if (action != null) action!,
        ],
      ),
    );
  }
}

/// كارت مؤشر (رقم + وصف + أيقونة ملوّنة).
class KpiCard extends StatelessWidget {
  const KpiCard({super.key, required this.value, required this.label, required this.icon, required this.color, this.onTap});
  final String value;
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GhazlCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            children: [
              IconTile(icon: icon, color: color, size: 36),
              const Spacer(),
              Text(
                value,
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color, height: 1),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).textTheme.bodySmall?.color ?? GhazlTheme.muted,
            ),
          ),
        ],
      ),
    );
  }
}

/// شارة حالة صغيرة.
class StatusPill extends StatelessWidget {
  const StatusPill(this.text, {super.key, required this.color, this.filled = false});
  final String text;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: filled ? color.withValues(alpha: 0.16) : color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}

/// كارت شبكة (أيقونة + عنوان + سطر صغير) زي شاشة «المزيد».
class GridTileCard extends StatelessWidget {
  const GridTileCard({super.key, required this.icon, required this.title, required this.subtitle, this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GhazlCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconTile(icon: icon, size: 42),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: Theme.of(context).textTheme.bodySmall?.color),
          ),
        ],
      ),
    );
  }
}

/// يقفل حوار بأمان: لو الـcontext اتفصل (حوار اتقفل خلاص أو الشاشة اتشالت)
/// بيرجع من غير ما يرمي — بدل `Navigator.of(context)!` اللي كان بيوقع التطبيق
/// لما المستخدم يدوس مرتين بسرعة أو الشاشة تتحدث والحوار مفتوح.
void closeDialog(BuildContext context, [dynamic result]) {
  if (!context.mounted) return;
  final nav = Navigator.maybeOf(context);
  if (nav == null || !nav.canPop()) return;
  nav.pop(result);
}

/// يرجّع ScaffoldMessenger بأمان (مفيش استثناء لو الـcontext اتفصل).
ScaffoldMessengerState? safeMessenger(BuildContext context) {
  if (!context.mounted) return null;
  return ScaffoldMessenger.maybeOf(context);
}
