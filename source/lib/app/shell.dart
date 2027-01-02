import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/access.dart';
import '../core/session.dart';
import 'theme.dart';

/// الهيكل: ٥ تبويبات في الشريط السفلي، والباقي جوه «المزيد».
/// زرار الرجوع: شاشة شاشة لحد الرئيسية، وبعدها ضغطة تانية تأكد الخروج.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  DateTime? _lastBack;

  /// التبويبات اللي الدور الحالي مسموح له بيها بس.
  List<(String, IconData, IconData, String)> get _tabs {
    final access = ref.read(accessProvider);
    return _allTabs.where((t) => access.canPath(t.$1)).toList();
  }

  static const _allTabs = [
    ('/home', Icons.home_outlined, Icons.home, 'الرئيسية'),
    ('/machines', Icons.precision_manufacturing_outlined, Icons.precision_manufacturing, 'الماكينات'),
    ('/maintenance/today', Icons.build_outlined, Icons.build, 'الصيانة'),
    ('/stock', Icons.inventory_2_outlined, Icons.inventory_2, 'المخازن'),
    ('/more', Icons.more_horiz, Icons.more_horiz, 'المزيد'),
  ];

  int get _index {
    for (var i = 0; i < _tabs.length; i++) {
      if (widget.location == _tabs[i].$1 || widget.location.startsWith('${_tabs[i].$1}/')) return i;
    }
    if (widget.location.startsWith('/ops') ||
        widget.location.startsWith('/quality') ||
        widget.location.startsWith('/calc') ||
        widget.location.startsWith('/team') ||
        widget.location.startsWith('/messages') ||
        widget.location.startsWith('/assistant') ||
        widget.location.startsWith('/settings')) {
      return 4;
    }
    return 0;
  }

  /// رجوع منطقي: قفّل الشاشة الحالية، ولو مفيش شاشة مكدّسة ارجع للرئيسية،
  /// وفي الرئيسية الضغطة الأولى تنبّه والتانية تخرج.
  void _onBack() {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
      return;
    }
    if (widget.location != '/home') {
      context.go('/home');
      return;
    }
    final now = DateTime.now();
    if (_lastBack != null && now.difference(_lastBack!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBack = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        content: Text('اضغط رجوع مرة تانية للخروج من البرنامج'),
        duration: Duration(seconds: 2),
      ));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _onBack();
      },
      child: Scaffold(
        body: SafeArea(child: widget.child),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => context.go(_tabs[i].$1),
          destinations: [
            for (final t in _tabs)
              NavigationDestination(icon: Icon(t.$2), selectedIcon: Icon(t.$3), label: t.$4),
          ],
        ),
      ),
    );
  }
}
