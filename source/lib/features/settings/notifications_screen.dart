import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/push_service.dart';

/// حالة الإشعارات على الجهاز ده: هل الإشعارات مسموحة؟ هل التوكن مسجل على
/// السيرفر؟ وزرار «إصلاح الإشعارات» بيعيد التسجيل ويبعت تنبيه تجريبي.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  PushStatus? _st;
  bool _busy = false;
  String _msg = '';
  /// حالة السيرفر الحقيقية من /push/status.
  int _srvDevices = -1;
  List<String> _srvTails = const [];
  String _srvLast = '';
  String _syncMsg = '';
  String _srvTail16 = '';
  String _srvRaw = '';
  String _httpState = '';
  String _chan = '';
  String _localTail16 = '';

  ApiClient get _api => ref.read(apiClientProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await loadPushStatus();
    if (!mounted) return;
    setState(() => _st = s);
    await _fetchServer();
  }

  static String _tail(String t) => t.length <= 8 ? t : t.substring(t.length - 8);
  static String _tailOf(String t) => t.length <= 16 ? t : t.substring(t.length - 16);

  /// بيقرا اللي السيرفر شايفه فعلًا، ولو التوكن المحلي مش مسجل عنده بيعيد
  /// التسجيل مرة واحدة ويقول للمستخدم إنه صلّح.
  Future<void> _fetchServer({bool retryOnMismatch = true}) async {
    // تقرير القنوات على الجهاز — المشتبه الرئيسي لو السيرفر بيبعت والجهاز ساكت.
    final chan = await channelsReport();
    if (mounted) setState(() => _chan = chan);
    try {
      final raw = await _api.get('/push/status');
      if (mounted) setState(() => _httpState = 'HTTP 200');
      final m = raw is Map ? raw : const <String, dynamic>{};
      final rawDevices = m['devices'] ?? m['tokens'] ?? m['items'] ?? m['subs'] ?? const [];
      // السيرفر بيرجّع «devices» كرقم في بعض النسخ — بنتعامل مع الحالتين.
      final list = rawDevices is num ? const [] : rawDevices;
      final countFromServer = rawDevices is num ? rawDevices.toInt() : -1;
      final tails = <String>[];
      if (list is List) {
        for (final d in list) {
          if (d is Map) {
            final t = '${d['token_tail'] ?? d['tail'] ?? d['token'] ?? d['fcm_tail'] ?? ''}';
            if (t.isNotEmpty) tails.add(t.length > 8 ? t.substring(t.length - 8) : t);
          } else if ('$d'.isNotEmpty) {
            tails.add(_tail('$d'));
          }
        }
      }
      final last = '${m['last_registration'] ?? m['last_at'] ?? m['updated_at'] ?? m['last_seen'] ?? ''}';
      // ملخّص رد السيرفر زي ما هو — للتشخيص لما حاجة تتناقض.
      final rawBits = <String>[];
      m.forEach((k, v) {
        if (v is Map || v is List) {
          rawBits.add('$k=${v is List ? v.length : '{}'}');
        } else {
          rawBits.add('$k=$v');
        }
      });
      final rawLine = rawBits.take(8).join(' · ');
      // السيرفر بيرجّع آخر ١٦ حرف من التوكن المسجل عنده — بنقارنهم بالتوكن المحلي.
      final srvTail16 = '${m['registered_tail16'] ?? m['tail16'] ?? ''}';
      final localTok = _st?.token ?? '';
      final localTail16 = localTok.length <= 16 ? localTok : localTok.substring(localTok.length - 16);
      final hasSrv = srvTail16.isNotEmpty;
      final mismatch = hasSrv && localTail16.isNotEmpty && srvTail16 != localTail16;
      if (!mounted) return;
      setState(() {
        _srvDevices = countFromServer >= 0
            ? countFromServer
            : (tails.isNotEmpty ? tails.length : (list is List ? list.length : 0));
        _srvTails = tails;
        _srvLast = last;
        if (hasSrv) _srvTail16 = srvTail16;
        _srvRaw = rawLine;
        _localTail16 = localTail16;
        if (mismatch) {
          _syncMsg = 'التوكن المحلي مختلف عن اللي على السيرفر — بنعيد التسجيل…';
        } else if (hasSrv && localTail16.isNotEmpty) {
          _syncMsg = 'التوكن المحلي مطابق للي على السيرفر';
        } else if (localTail16.isEmpty) {
          _syncMsg = 'مفيش توكن محلي لسه';
        }
      });
      if (mismatch && retryOnMismatch) {
        // إعادة تسجيل مرة واحدة وبعدها نقرا الحالة تاني.
        await registerPush(_api, force: true);
        if (!mounted) return;
        setState(() => _st = pushStatus);
        await _fetchServer(retryOnMismatch: false);
        if (!mounted) return;
        setState(() => _syncMsg = _srvTail16 == _localTail16
            ? 'التوكن كان مختلف — اتصلحت تلقائيًا واتسجل من جديد'
            : 'التوكن لسه مختلف بعد إعادة التسجيل — جرّب «إصلاح الإشعارات» أو أعد تشغيل التطبيق');
      }
    } catch (e) {
      if (!mounted) return;
      final code = e is ApiException ? e.status : 0;
      setState(() {
        _httpState = code > 0 ? 'HTTP $code' : 'مفيش رد';
        // ممنوع نحط التوكن المحلي مكان «مسجل على السيرفر» لو الرد فشل.
        _srvTail16 = '';
        _srvDevices = -1;
        _syncMsg = 'مش قادر أقرأ من السيرفر: $e';
      });
    }
  }

  Future<void> _fix() async {
    setState(() {
      _busy = true;
      _msg = '';
    });
    final s = await registerPush(_api, force: true);
    if (!mounted) return;
    setState(() {
      _st = s;
      _busy = false;
      _msg = s.registered
          ? 'اتسجل التوكن على السيرفر — دوس «تنبيه تجريبي» للتأكد إنه بيوصل'
          : 'التسجيل ما نجحش: ${s.lastError}';
    });
    await _fetchServer(retryOnMismatch: false);
  }

  Future<void> _testLocal() async {
    final ok = await showLocalTestNotification();
    if (!mounted) return;
    setState(() {
      _msg = ok
          ? 'طلع تنبيه محلي على النظام — لو مش شايفه يبقى إشعارات التطبيق مقفولة من إعدادات الجهاز'
          : 'تعذر عرض التنبيه المحلي — الإذن مقفول أو القناة مش متاحة';
    });
  }

  Future<void> _test() async {
    setState(() {
      _busy = true;
      _msg = '';
    });
    final t = await sendTestPush(_api);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _msg = t;
    });
    // نحدّث حالة السيرفر بعد التنبيه عشان الشاشة تعكس النتيجة الحقيقية.
    await _fetchServer(retryOnMismatch: false);
  }

  String _when(String iso) {
    if (iso.isEmpty) return '—';
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t != null) {
      String two(int v) => v.toString().padLeft(2, '0');
      return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
    }
    return iso.replaceAll('T', ' ').split('.').first;
  }

  @override
  Widget build(BuildContext context) {
    final s = _st;
    final ok = s?.registered == true;
    return Scaffold(
      appBar: AppBar(title: const Text('حالة الإشعارات')),
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          GhazlCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      ok ? Icons.notifications_active_outlined : Icons.notifications_off_outlined,
                      color: ok ? GhazlTheme.navy : GhazlTheme.danger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s == null
                            ? 'بنقرا الحالة…'
                            : (ok ? 'الإشعارات مسجلة على السيرفر' : 'الإشعارات مش مسجلة'),
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _row('صلاحية الإشعارات', s == null ? '—' : pushPermissionLabel(s.permission)),
                _row('التوكن (محلي)', (s?.token ?? '').isEmpty ? 'مفيش' : '…${_localTail16.isNotEmpty ? _localTail16 : _tailOf(s!.token)}'),
                _row('مسجل على السيرفر', _srvTail16.isEmpty ? '—' : '…$_srvTail16'),
                _row('آخر محاولة', _when(s?.lastAt ?? '')),
                if ((s?.lastError ?? '').isNotEmpty) _row('آخر خطأ', s!.lastError, bad: true),
                if ((s?.serverNote ?? '').isNotEmpty) _row('ملاحظة السيرفر', s!.serverNote),
                const Divider(height: 14),
                if (_httpState.isNotEmpty) _row('رد السيرفر', _httpState),
                _row('على السيرفر', _srvDevices < 0 ? 'مش مقروء' : '$_srvDevices جهاز'),
                if (_srvTails.isNotEmpty) _row('ذيول التوكن', _srvTails.join(' · ')),
                if (_srvLast.isNotEmpty) _row('آخر تسجيل', _when(_srvLast)),
                if (_syncMsg.isNotEmpty) _row('المطابقة', _syncMsg),
                if (_srvRaw.isNotEmpty) _row('تفاصيل الرد', _srvRaw),
                if (_chan.isNotEmpty) _row('قنوات الجهاز', _chan),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // الأزرار تحت بعض بعرض الصفحة — النص العربي مايتزنقش رأسياً ولا يتكسر.
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _busy ? null : _fix,
              icon: const Icon(Icons.build_outlined, size: 18),
              label: const Text('إصلاح الإشعارات', maxLines: 2, textAlign: TextAlign.center),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _test,
              icon: const Icon(Icons.send_outlined, size: 18),
              label: const Text('تنبيه تجريبي من السيرفر', maxLines: 2, textAlign: TextAlign.center),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _testLocal,
              icon: const Icon(Icons.notifications_active_outlined, size: 18),
              label: const Text('تنبيه محلي (من غير سيرفر)', maxLines: 2, textAlign: TextAlign.center),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
            ),
          ),
          if (_msg.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(_msg, style: const TextStyle(fontSize: 12.5)),
          ],
          const SizedBox(height: 16),
          GhazlCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text('لو الإشعارات مسجلة وماوصلتش', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                SizedBox(height: 6),
                Text(
                  '١. إعدادات التليفون ← التطبيقات ← إدارة شركات الغزل ← الإشعارات: خلّيها مسموحة.\n'
                  '٢. البطارية ← «غير مقيد» أو «بدون تحسين» — التوفير بيمنع الإشعار والتطبيق مقفول.\n'
                  '٣. ارجع هنا ودوس «إصلاح الإشعارات» بعد أي تغيير في الإعدادات.',
                  style: TextStyle(fontSize: 12, height: 1.6),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String k, String v, {bool bad = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 110,
              child: Text(k, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ),
            Expanded(
              child: Text(
                v,
                style: TextStyle(fontSize: 12.5, color: bad ? GhazlTheme.danger : null),
              ),
            ),
          ],
        ),
      );
}
