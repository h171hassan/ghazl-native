import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/prefs.dart';
import '../../core/session.dart';
import '../common/user_avatar.dart';
import 'call_controller.dart';

/// شاشة المكالمة الصوتية: خلفية من الإعدادات، اسم الطرف التاني، الحالة/المدة،
/// وأزرار الكتم والسبيكر والإنهاء (أو الرد والرفض للمكالمة الجاية).
class CallScreen extends ConsumerStatefulWidget {
  const CallScreen({super.key});

  static const backgrounds = <String, List<Color>>{
    'navy': [Color(0xFF0F1E33), Color(0xFF16283A)],
    'night': [Color(0xFF0B0F1A), Color(0xFF1A2233)],
    'forest': [Color(0xFF07231A), Color(0xFF123A2B)],
    'plum': [Color(0xFF1B0F26), Color(0xFF2E1A3D)],
    'charcoal': [Color(0xFF121212), Color(0xFF232323)],
  };

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen> {
  final AudioPlayer _ring = AudioPlayer();
  bool _ringing = false;
  bool _nameTried = false;
  String _nameForConv = '';
  String _peerUser = '';

  @override
  void initState() {
    super.initState();
    _ring.setReleaseMode(ReleaseMode.loop);
    _ring.setVolume(0.9);
    Future.microtask(() async {
      final c = ref.read(callControllerProvider.notifier);
      if (ref.read(callControllerProvider).phase == CallPhase.idle) {
        await c.checkIncoming();
      }
    });
  }

  @override
  void dispose() {
    _ring.stop();
    _ring.dispose();
    super.dispose();
  }

  /// رنة المكالمة: بتشتغل للمتصل (ringback) وللمستقبل (رنة) وبتقف أول ما المكالمة تبدأ.
  Future<void> _syncRing(CallState call) async {
    final shouldRing = call.phase == CallPhase.incoming ||
        call.phase == CallPhase.outgoing ||
        call.phase == CallPhase.connecting;
    if (shouldRing && !_ringing) {
      _ringing = true;
      try {
        await _ring.play(AssetSource('sounds/ring.mp3'));
      } catch (_) {}
    } else if (!shouldRing && _ringing) {
      _ringing = false;
      try {
        await _ring.stop();
      } catch (_) {}
    }
  }

  /// لو السيرفر مبعش اسم الطرف التاني في حدث المكالمة، بنجيبه من المحادثة.
  Future<void> _fillPeerName(CallState call) async {
    if (call.peerName.trim().isNotEmpty && call.peerName != 'مكالمة واردة') return;
    if (call.convId.isEmpty) return;
    if (_nameTried && _nameForConv == call.convId) return;
    _nameTried = true;
    _nameForConv = call.convId;
    try {
      final raw = await ref.read(apiClientProvider).get('/conv/messages', query: {'id': call.convId});
      if (raw is! Map) return;
      var name = (raw['title'] ?? '').toString().trim();
      final me = ref.read(sessionProvider).value;
      final myNames = {me?.username ?? '', me?.name ?? ''}..removeWhere((e) => e.isEmpty);
      // اسم الطرف التاني بس — ممنوع يظهر اسمي على شاشة المكالمة.
      final people = (raw['members'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((m) => (m['name'] ?? m['username'] ?? '').toString())
          .where((n) => n.isNotEmpty && !myNames.contains(n))
          .toList();
      for (final m in (raw['members'] as List? ?? const []).whereType<Map<String, dynamic>>()) {
        final u = (m['username'] ?? '').toString();
        final n = (m['name'] ?? '').toString();
        if (u.isEmpty || myNames.contains(u) || myNames.contains(n)) continue;
        _peerUser = u;
        break;
      }
      if (name.isEmpty || myNames.contains(name)) {
        name = people.isEmpty ? '' : people.join('، ');
      }
      if (name.isNotEmpty) {
        ref.read(callControllerProvider.notifier).setPeerName(name);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final call = ref.watch(callControllerProvider);
    final ctrl = ref.read(callControllerProvider.notifier);
    // الرنة والاسم بيتحدّثوا مع كل تغيير في حالة المكالمة.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncRing(call);
      _fillPeerName(call);
    });
    final prefs = ref.watch(prefsProvider);
    final colors = CallScreen.backgrounds[prefs.callBg] ?? CallScreen.backgrounds['navy']!;
    final incoming = call.phase == CallPhase.incoming;
    final ended = call.phase == CallPhase.ended || call.phase == CallPhase.failed;
    final title = call.peerName.isEmpty ? 'مكالمة' : call.peerName;

    String subtitle;
    switch (call.phase) {
      case CallPhase.incoming:
        subtitle = 'مكالمة صوتية جاية';
        break;
      case CallPhase.outgoing:
      case CallPhase.connecting:
        subtitle = call.status.isEmpty ? 'بيرن…' : call.status;
        break;
      case CallPhase.active:
        subtitle = 'مكالمة شغالة — ${_mmss(call.seconds)}';
        break;
      case CallPhase.ended:
      case CallPhase.failed:
        subtitle = call.status.isEmpty ? 'المكالمة انتهت' : call.status;
        break;
      case CallPhase.idle:
        subtitle = 'مفيش مكالمة';
        break;
    }

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 50),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.10),
                  shape: BoxShape.circle,
                ),
                child: UserAvatar(
                  username: _peerUser.isEmpty ? call.peerName : _peerUser,
                  name: call.peerName.isEmpty ? 'مكالمة' : call.peerName,
                  radius: 46,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13),
              ),
              // سطر تشخيص صغير: حالة ICE ووصول صوت الطرف التاني — عشان أي
              // شكوى «مفيش صوت» تبقى قاطعة من غير لوجات.
              if (call.phase == CallPhase.connecting || call.phase == CallPhase.active)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 24, right: 24),
                  child: Text(
                    'ICE: ${call.ice.isEmpty ? '—' : call.ice} · صوت الطرف التاني: ${call.remoteAudio ? 'واصل' : 'لسه'}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 11),
                  ),
                ),
              const Spacer(),
              if (call.phase == CallPhase.active || call.phase == CallPhase.connecting)
                Padding(
                  padding: const EdgeInsets.only(bottom: 26),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _toggle(
                        icon: call.muted ? Icons.mic_off : Icons.mic,
                        label: call.muted ? 'مكتوم' : 'كتم',
                        on: call.muted,
                        onTap: ctrl.toggleMute,
                      ),
                      const SizedBox(width: 26),
                      _toggle(
                        icon: Icons.volume_up,
                        label: 'سبيكر',
                        on: call.speaker,
                        onTap: () => ctrl.toggleSpeaker(),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 54),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    if (incoming)
                      _round(
                        color: const Color(0xFF2E9E5B),
                        icon: Icons.call,
                        label: 'رد',
                        onTap: () => ctrl.accept(),
                      )
                    else if (!ended)
                      _round(
                        color: const Color(0xFFD93A2B),
                        icon: Icons.call_end,
                        label: 'إنهاء',
                        onTap: () => ctrl.hangup(),
                      ),
                    if (incoming)
                      _round(
                        color: const Color(0xFFD93A2B),
                        icon: Icons.call_end,
                        label: 'رفض',
                        onTap: () => ctrl.hangup(decline: true),
                      ),
                    if (ended)
                      _round(
                        color: const Color(0xFF2C3E50),
                        icon: Icons.close,
                        label: 'تمام',
                        onTap: () {
                          ctrl.reset();
                          Navigator.of(context).maybePop();
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _mmss(int s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final r = (s % 60).toString().padLeft(2, '0');
    return '$m:$r';
  }

  Widget _toggle({
    required IconData icon,
    required String label,
    required bool on,
    required VoidCallback onTap,
  }) {
    return Column(
      children: [
        Material(
          color: Colors.white.withValues(alpha: on ? 0.28 : 0.12),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 56,
              height: 56,
              child: Icon(icon, color: Colors.white, size: 24),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11)),
      ],
    );
  }

  Widget _round({required Color color, required IconData icon, required String label, VoidCallback? onTap}) {
    return Column(
      children: [
        Material(
          color: color,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 132,
              height: 56,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Text(label, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
