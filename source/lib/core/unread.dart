import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'session.dart';

/// عدد الرسايل غير المقروءة في كل المحادثات — بيغذّي الشارة الرقمية على
/// أيقونة الرسايل. بيتحدث كل ٤٥ ثانية وعند أي إجراء (فتح/إرسال).
class UnreadNotifier extends Notifier<int> {
  Timer? _timer;

  @override
  int build() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 45), (_) => refresh());
    ref.onDispose(() => _timer?.cancel());
    Future<void>.microtask(refresh);
    return 0;
  }

  Future<void> refresh() async {
    try {
      final raw = await ref.read(apiClientProvider).getQuiet('/conv');
      final list = (raw is Map ? raw['conversations'] : raw) as List? ?? const [];
      var n = 0;
      for (final c in list) {
        if (c is Map) {
          final v = int.tryParse('${c['unread'] ?? 0}') ?? 0;
          if (v > 0) n += v;
        }
      }
      state = n;
    } catch (_) {}
  }

  void clear() => state = 0;
}

final unreadProvider = NotifierProvider<UnreadNotifier, int>(UnreadNotifier.new);
