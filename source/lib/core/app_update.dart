import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/version.dart';
import 'app_reset.dart';

/// حالة «آخر وضع»: هل التطبيق قديم ولازم يتحدّث قبل أي استخدام؟
class AppUpdateState {
  const AppUpdateState({
    this.checked = false,
    this.required = false,
    this.latest = '',
    this.url = '',
    this.settingsReset = false,
  });

  final bool checked;
  final bool required;
  final String latest;
  final String url;
  final bool settingsReset;

  AppUpdateState copyWith({
    bool? checked,
    bool? required,
    String? latest,
    String? url,
    bool? settingsReset,
  }) =>
      AppUpdateState(
        checked: checked ?? this.checked,
        required: required ?? this.required,
        latest: latest ?? this.latest,
        url: url ?? this.url,
        settingsReset: settingsReset ?? this.settingsReset,
      );
}

const _versionUrl = 'https://textiles-analysis.pages.dev/app/version';

/// مقارنة إصدارات بسيطة: 2.9.2 > 2.9.1 > 2.8.10
bool isNewer(String a, String b) {
  List<int> parts(String s) => s
      .split('.')
      .map((x) => int.tryParse(x.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
      .toList();
  final x = parts(a);
  final y = parts(b);
  for (var i = 0; i < 3; i++) {
    final xi = i < x.length ? x[i] : 0;
    final yi = i < y.length ? y[i] : 0;
    if (xi != yi) return xi > yi;
  }
  return false;
}

class AppUpdateNotifier extends Notifier<AppUpdateState> {
  @override
  AppUpdateState build() {
    Future<void>.microtask(check);
    return const AppUpdateState();
  }

  /// بيقرا آخر إصدار من السيرفر، ولو أعلى من نسخة التطبيق بيقفل الاستخدام
  /// بشاشة تحديث إجبارية. وكمان بيطبّق `settings_version`: لو اتغير، بيمسح
  /// الكاش والإعدادات المحلية القديمة.
  Future<void> check() async {
    try {
      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 8),
      ));
      final res = await dio.get<String>(_versionUrl, options: Options(responseType: ResponseType.plain));
      final raw = res.data ?? '';
      if (raw.isEmpty) return;
      final j = jsonDecode(raw);
      if (j is! Map) return;
      final latest = '${j['version'] ?? ''}'.trim();
      final url = '${j['url'] ?? ''}'.trim();
      final settingsVersion = int.tryParse('${j['settings_version'] ?? ''}') ?? 0;

      var reset = false;
      final sp = await SharedPreferences.getInstance();
      final seenSettings = sp.getInt('settings_version') ?? 0;
      if (settingsVersion > 0 && settingsVersion != seenSettings) {
        await hardResetLocalState();
        await sp.setInt('settings_version', settingsVersion);
        reset = true;
      }

      final needs = latest.isNotEmpty && isNewer(latest, kAppVersion);
      state = AppUpdateState(
        checked: true,
        required: needs,
        latest: latest,
        url: url.isEmpty ? 'https://textiles-analysis.pages.dev/download/app' : url,
        settingsReset: reset,
      );
    } catch (_) {
      state = state.copyWith(checked: true);
    }
  }
}

final appUpdateProvider = NotifierProvider<AppUpdateNotifier, AppUpdateState>(AppUpdateNotifier.new);
