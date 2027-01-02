import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// إعدادات البرنامج المحلية: الوضع الليلي واللغة.
class AppPrefs {
  AppPrefs({required this.dark, required this.lang, this.accent = 'blue', this.callBg = 'navy'});
  final bool dark;
  final String lang; // 'ar' أو 'en'
  final String accent; // مفتاح من GhazlTheme.accents
  final String callBg; // خلفية شاشة المكالمة

  AppPrefs copyWith({bool? dark, String? lang, String? accent, String? callBg}) => AppPrefs(
        dark: dark ?? this.dark,
        lang: lang ?? this.lang,
        accent: accent ?? this.accent,
        callBg: callBg ?? this.callBg,
      );
}

class PrefsNotifier extends Notifier<AppPrefs> {
  static const _kDark = 'pref_dark';
  static const _kLang = 'pref_lang';
  static const _kAccent = 'pref_accent';
  static const _kCallBg = 'pref_call_bg';

  @override
  AppPrefs build() {
    _load();
    return AppPrefs(dark: false, lang: 'ar', accent: 'blue');
  }

  Future<void> _load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      state = AppPrefs(
        dark: sp.getBool(_kDark) ?? false,
        lang: sp.getString(_kLang) ?? 'ar',
        accent: sp.getString(_kAccent) ?? 'blue',
        callBg: sp.getString(_kCallBg) ?? 'navy',
      );
    } catch (_) {}
  }

  Future<void> setDark(bool v) async {
    state = state.copyWith(dark: v);
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_kDark, v);
    } catch (_) {}
  }

  Future<void> setAccent(String v) async {
    state = state.copyWith(accent: v);
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_kAccent, v);
    } catch (_) {}
  }

  Future<void> setCallBg(String v) async {
    state = state.copyWith(callBg: v);
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_kCallBg, v);
    } catch (_) {}
  }

  Future<void> setLang(String v) async {
    state = state.copyWith(lang: v);
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_kLang, v);
    } catch (_) {}
  }
}

final prefsProvider = NotifierProvider<PrefsNotifier, AppPrefs>(PrefsNotifier.new);

ThemeMode themeModeOf(AppPrefs p) => p.dark ? ThemeMode.dark : ThemeMode.light;
