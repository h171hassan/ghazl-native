import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/time_fmt.dart';

/// ربط تليجرام بالكود:
/// - الحالة: GET /wa/telegram-check
/// - كود جديد: POST /wa/telegram-code
/// - التحقق: بولينج على /wa/telegram-check كل ٤ ثواني
/// - فك الربط: POST /wa/telegram-unlink
class TelegramLinkScreen extends ConsumerStatefulWidget {
  const TelegramLinkScreen({super.key});

  @override
  ConsumerState<TelegramLinkScreen> createState() => _TelegramLinkScreenState();
}

class _TelegramLinkScreenState extends ConsumerState<TelegramLinkScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;

  bool _linked = false;
  String _name = '';
  String _bot = '';
  String _since = '';

  String _code = '';
  int _secondsLeft = 0;
  Timer? _tick;
  Timer? _poll;

  ApiClient get _api => ref.read(apiClientProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  void _stopTimers() {
    _tick?.cancel();
    _poll?.cancel();
    _tick = null;
    _poll = null;
  }

  String get _botHandle => _bot.replaceAll('@', '').trim();
  Uri get _botUrl => Uri.parse('https://t.me/${_botHandle.isEmpty ? 'Ghazl_Factory_Alerts_7391_bot' : _botHandle}');

  static String _prettyDate(String iso) => iso.isEmpty ? '' : fmtDate(iso);

  void _applyStatus(Map map) {
    _linked = map['linked'] == true || (map['linked'] == null && map['ok'] == true && (map['telegram_chat_id'] ?? map['chat_id'] ?? '').toString().isNotEmpty);
    final bot = (map['bot'] ?? '').toString();
    if (bot.isNotEmpty) _bot = bot;
    _name = (map['name'] ?? '').toString();
    _since = _prettyDate((map['since'] ?? '').toString());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.get('/wa/telegram-check');
      final map = (data is Map) ? data : <String, dynamic>{};
      if (!mounted) return;
      setState(() {
        _applyStatus(map);
        _loading = false;
        if (_linked) {
          _code = '';
          _stopTimers();
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'GET /wa/telegram-check: ${e.message}';
      });
    }
  }

  Future<void> _requestCode() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      final data = await _api.post('/wa/telegram-code');
      final map = (data is Map) ? data : <String, dynamic>{};
      final bot = (map['bot'] ?? '').toString();
      if (!mounted) return;
      if (map['already_linked'] == true) {
        setState(() => _busy = false);
        await _load();
        return;
      }
      final code = (map['code'] ?? '').toString();
      final ttl = int.tryParse('${map['ttl_seconds'] ?? 600}') ?? 600;
      setState(() {
        _busy = false;
        if (bot.isNotEmpty) _bot = bot;
        _code = code;
        _secondsLeft = ttl;
      });
      if (code.isEmpty) {
        messenger.showSnackBar(const SnackBar(content: Text('السيرفر مجابش كود — جرّب تاني')));
        return;
      }
      _startTimers();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'POST /wa/telegram-code: ${e.message}';
      });
    }
  }

  void _startTimers() {
    _stopTimers();
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _secondsLeft = _secondsLeft > 0 ? _secondsLeft - 1 : 0);
      if (_secondsLeft <= 0) {
        _stopTimers();
        setState(() => _code = '');
      }
    });
    _poll = Timer.periodic(const Duration(seconds: 4), (_) => _pollOnce());
  }

  Future<void> _pollOnce() async {
    if (!mounted || _linked) return;
    try {
      final data = await _api.get('/wa/telegram-check');
      final map = (data is Map) ? data : <String, dynamic>{};
      if (!mounted) return;
      final wasLinked = _linked;
      setState(() => _applyStatus(map));
      if (_linked && !wasLinked) {
        _stopTimers();
        setState(() => _code = '');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم الربط ✅ التنبيهات هتوصلك على تليجرام')),
        );
      }
    } on ApiException {
      // بولينج صامت: لو الشبكة قطعت بنكمل لحد ما الوقت يخلص.
    }
  }

  Future<void> _unlink() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('فك ربط تليجرام'),
        content: const Text('مش هتوصلك تنبيهات على تليجرام لحد ما تربطه تاني.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('فك الربط')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final data = await _api.post('/wa/telegram-unlink');
      final map = (data is Map) ? data : <String, dynamic>{};
      final unlinked = map['unlinked'] == true;
      if (!mounted) return;
      setState(() {
        _busy = false;
        _linked = false;
        _name = '';
        _since = '';
      });
      messenger.showSnackBar(SnackBar(
        content: Text(unlinked ? 'تم فك الربط' : 'الحساب مش مربوط أصلاً'),
      ));
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتنسخ')));
  }

  String get _mmss {
    final m = (_secondsLeft ~/ 60).toString().padLeft(2, '0');
    final s = (_secondsLeft % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ربط تليجرام')),
      backgroundColor: GhazlTheme.bg,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  GhazlCard(
                    child: Row(
                      children: const [
                        IconTile(icon: Icons.campaign_outlined, color: GhazlTheme.navy, size: 40),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'التنبيهات اللي توصلك على تليجرام هي الخاصة بوظيفتك — '
                            'الصيانة بتوصلها صياناتها، الجودة حالاتها، المخازن حركتها، والاعتمادات للمدير.',
                            style: TextStyle(fontSize: 11.5, height: 1.6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  _statusCard(),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    GhazlCard(
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: Color(0xFFB91C1C), size: 20),
                          const SizedBox(width: 8),
                          Expanded(child: Text(_error!, style: const TextStyle(fontSize: 12))),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (_linked) _linkedCard() else if (_code.isEmpty) _startCard() else _codeCard(),
                  const SizedBox(height: 10),
                  GhazlCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text('قواعد الربط',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: GhazlTheme.navy)),
                        SizedBox(height: 6),
                        Text('• كود واحد لكل عضو — لو طلبت كود جديد القديم بيلغي.',
                            style: TextStyle(fontSize: 11.5, color: GhazlTheme.muted, height: 1.6)),
                        Text('• الكود بيتحرق بعد أول استخدام.',
                            style: TextStyle(fontSize: 11.5, color: GhazlTheme.muted, height: 1.6)),
                        Text('• حساب تليجرام واحد لكل عضو، والشات الواحد بيرتبط بعضو واحد.',
                            style: TextStyle(fontSize: 11.5, color: GhazlTheme.muted, height: 1.6)),
                        Text('• كل عضو بيربط حسابه بنفسه — وفصل حساب حد تاني للمدير بس.',
                            style: TextStyle(fontSize: 11.5, color: GhazlTheme.muted, height: 1.6)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }

  Widget _statusCard() => GhazlCard(
        child: Row(
          children: [
            IconTile(
              icon: _linked ? Icons.check_circle : Icons.link_off,
              color: _linked ? const Color(0xFF15803D) : GhazlTheme.muted,
              size: 44,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_linked ? 'مربوط بتليجرام' : 'مش مربوط',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(
                    _linked
                        ? '${_name.isEmpty ? 'حسابك' : _name}${_since.isEmpty ? '' : ' — من $_since'}'
                        : 'اربط حسابك عشان التنبيهات والمكالمات توصلك على تليجرام',
                    style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted),
                  ),
                  if (_botHandle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text('البوت: @$_botHandle',
                        style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                  ],
                ],
              ),
            ),
          ],
        ),
      );

  Widget _startCard() => GhazlCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('ربط الحساب',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text(
              'هنطلّعلك كود، تبعتُه للبوت على تليجرام، والحساب بيتربط على طول.',
              style: TextStyle(fontSize: 11.5, color: GhazlTheme.muted, height: 1.5),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _busy ? null : _requestCode,
              icon: _busy
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.vpn_key_outlined, size: 18),
              label: const Text('طلّع كود الربط'),
            ),
          ],
        ),
      );

  Widget _codeCard() => GhazlCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('ابعت الكود ده للبوت على تليجرام',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                color: GhazlTheme.navy.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(GhazlTheme.radius),
              ),
              child: Column(
                children: [
                  Text(
                    _code,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: 6, color: GhazlTheme.navy),
                  ),
                  const SizedBox(height: 4),
                  Text('باقي $_mmss',
                      style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'افتح تليجرام وابعت الكود ده للبوت @$_botHandle',
              style: const TextStyle(fontSize: 12, height: 1.6),
            ),
            const SizedBox(height: 4),
            const Text(
              'لو الكود اتبعت من شات مربوط بحساب تاني، الربط هيتحوّل للحساب ده.',
              style: TextStyle(fontSize: 10.5, color: GhazlTheme.muted, height: 1.5),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => launchUrl(_botUrl, mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.telegram, size: 18),
                    label: const Text('افتح البوت'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _copy(_code),
                    icon: const Icon(Icons.copy, size: 17),
                    label: const Text('انسخ الكود'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('بنستنى الربط… الشاشة هتتحدث لوحدها',
                      style: TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                ),
                TextButton(onPressed: _pollOnce, child: const Text('تحققت')),
              ],
            ),
            if (_busy) const LinearProgressIndicator(minHeight: 2),
          ],
        ),
      );

  Widget _linkedCard() => GhazlCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('التنبيهات بتوصل على تليجرام',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            const Text(
              'لو التنبيهات واقفة، جرّب تفك الربط وتربطه تاني بكود جديد.',
              style: TextStyle(fontSize: 11.5, color: GhazlTheme.muted, height: 1.5),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _busy ? null : _unlink,
              icon: const Icon(Icons.link_off, size: 18),
              label: const Text('فك الربط'),
            ),
          ],
        ),
      );
}
