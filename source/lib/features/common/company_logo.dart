import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';

/// شعار الشركة من السيرفر: بيتحمّل مرة، وبيتعاد تحميله بعد أي رفع/حذف.
final companyLogoProvider = FutureProvider.autoDispose<Uint8List?>((ref) async {
  final api = ref.read(apiClientProvider);
  try {
    final bytes = await api.getBytes('/company/logo');
    if (bytes.isEmpty) return null;
    return Uint8List.fromList(bytes);
  } catch (_) {
    return null;
  }
});

/// شعار الشركة بأي مقاس — ولو مفيش شعار بيرجع للحروف الأولى من اسم الشركة.
class CompanyLogo extends ConsumerWidget {
  const CompanyLogo({super.key, this.size = 40, this.radius = 10});

  final double size;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).value;
    final logo = ref.watch(companyLogoProvider);
    return logo.when(
      data: (bytes) {
        if (bytes == null || bytes.isEmpty) {
          return _fallback(me?.companyName ?? 'الشركة');
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Image.memory(
            bytes,
            width: size,
            height: size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
          ),
        );
      },
      loading: () => SizedBox(width: size, height: size),
      error: (_, __) => _fallback(me?.companyName ?? 'الشركة'),
    );
  }

  Widget _fallback(String name) {
    final clean = name.trim();
    // شاشة الدخول: مفيش شركة لسه — بنعرض أيقونة، مش أول حرفين من «الشركة»
    // (كانت بتطلع «ال» لوحدها على صفحة تسجيل الدخول).
    if (clean.isEmpty || clean == 'الشركة') {
      // شعار البرنامج الموجود في الأصول (نفس أيقونة التطبيق) بدل أيقونة عامة.
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.asset(
          'assets/icon/app_icon.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFF1D4E89).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(radius),
            ),
            child: Icon(Icons.precision_manufacturing_outlined,
                size: size * 0.55, color: const Color(0xFF1D4E89)),
          ),
        ),
      );
    }
    final initials = clean.isEmpty ? 'غ' : (clean.length >= 2 ? clean.substring(0, 2) : clean);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFF1D4E89).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Text(
        initials,
        style: TextStyle(
          fontSize: size * 0.34,
          fontWeight: FontWeight.w800,
          color: const Color(0xFF1D4E89),
        ),
      ),
    );
  }
}

/// اسم الشركة + الشعار في سطر واحد (للترويسات).
class CompanyHeader extends ConsumerWidget {
  const CompanyHeader({super.key, this.title, this.subtitle});

  final String? title;
  final String? subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).value;
    return Row(
      children: [
        const CompanyLogo(size: 38),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title ?? (me?.companyName.isNotEmpty == true ? me!.companyName : 'إدارة شركات الغزل'),
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (subtitle != null)
                Text(subtitle!,
                    style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ],
    );
  }
}
