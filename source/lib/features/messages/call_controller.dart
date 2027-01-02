import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../core/api_client.dart';
import '../../core/audio_boost.dart';
import '../../core/session.dart';
import '../../core/push_service.dart';

/// حالة المكالمة على الشاشة.
enum CallPhase { idle, outgoing, incoming, connecting, active, ended, failed }

class CallState {
  const CallState({
    this.phase = CallPhase.idle,
    this.id = '',
    this.convId = '',
    this.peerName = '',
    this.status = '',
    this.muted = false,
    this.speaker = false,
    this.seconds = 0,
    this.ice = '',
    this.remoteAudio = false,
  });

  final CallPhase phase;
  final String id;
  final String convId;
  final String peerName;
  final String status;
  final bool muted;
  final bool speaker;
  final int seconds;
  /// حالة ICE للعرض والتشخيص: new/checking/connected/failed…
  final String ice;
  /// وصل تراك صوت من الطرف التاني؟
  final bool remoteAudio;

  bool get busy => phase == CallPhase.outgoing || phase == CallPhase.incoming ||
      phase == CallPhase.connecting || phase == CallPhase.active;

  CallState copyWith({
    CallPhase? phase,
    String? id,
    String? convId,
    String? peerName,
    String? status,
    bool? muted,
    bool? speaker,
    int? seconds,
    String? ice,
    bool? remoteAudio,
  }) =>
      CallState(
        phase: phase ?? this.phase,
        id: id ?? this.id,
        convId: convId ?? this.convId,
        peerName: peerName ?? this.peerName,
        status: status ?? this.status,
        muted: muted ?? this.muted,
        speaker: speaker ?? this.speaker,
        seconds: seconds ?? this.seconds,
        ice: ice ?? this.ice,
        remoteAudio: remoteAudio ?? this.remoteAudio,
      );

  static const idle = CallState();
}

/// مكالمة صوتية حقيقية: WebRTC + تبادل SDP على مسارات السيرفر الموجودة
/// (`/call/start` و`/call/poll` و`/call/answer` و`/call/end`).
class CallController extends Notifier<CallState> {
  RTCPeerConnection? _pc;
  MediaStream? _local;
  MediaStream? _remote;
  Timer? _poll;
  Timer? _tick;
  Timer? _ringTimeout;
  Timer? _connectTimeout;
  /// الاتصال اتفتح على مستوى ICE؟
  bool _iceOk = false;
  /// وصل تراك صوت فعليًا من الطرف التاني؟
  bool _gotAudio = false;
  Timer? _audioGrace;

  @override
  CallState build() {
    ref.onDispose(_stop);
    return CallState.idle;
  }

  ApiClient get _api => ref.read(apiClientProvider);

  /// القايمة الاحتياطية: STUN بس — بتستخدم لو السيرفر مش بيرد على /call/ice.
  /// من غير TURN أي مكالمة بين شبكتين مختلفتين (موبايل + واي فاي) هتفشل عند طرف
  /// واحد بس، وده اللي كان بيخلي المتصل يقول «الصوت مش واصل» والتاني يعد ثواني.
  static const Map<String, dynamic> _fallbackIce = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
    ],
    'sdpSemantics': 'unified-plan',
  };

  static Map<String, dynamic>? _iceCache;

  /// إعدادات ICE من السيرفر (فيها TURN) — مرة واحدة لكل تشغيل التطبيق.
  Future<Map<String, dynamic>> _iceConfig() async {
    final cached = _iceCache;
    if (cached != null) return cached;
    try {
      final raw = await _api.getQuiet('/call/ice');
      final list = raw is Map ? raw['iceServers'] : null;
      if (list is List && list.isNotEmpty) {
        _iceCache = {
          'iceServers': list,
          'sdpSemantics': 'unified-plan',
        };
        return _iceCache!;
      }
    } catch (_) {}
    _iceCache = _fallbackIce;
    return _fallbackIce;
  }

  /// تجهيز إعدادات ICE (ومعاها TURN) قبل أي مكالمة — عشان بداية الاتصال
  /// ما تدفعش تمن طلب الشبكة وقت الرنة.
  Future<void> warmIce() async {
    try {
      await _iceConfig();
    } catch (_) {}
  }

  /// عدد الـcandidates اللي اتجمعت — بيتعرض في التشخيص على الشاشة.
  int _candCount = 0;

  /// الـSDP فيه candidates فعلًا؟ من غيرهم المكالمة ميتة من أولها.
  bool _hasCandidate(String sdp) => sdp.contains('a=candidate:');

  /// بدء مكالمة من طرف المتصل.
  /// مسار الصوت الصح للمكالمة: سماعة الأذن (earpiece) افتراضيًا،
  /// ومستوى صوت المكالمة (voice call) مش مستوى الميديا — عشان الصوت يبقى طبيعي.
  Future<void> _setupAudio({bool speaker = false}) async {
    try {
      await Helper.setAndroidAudioConfiguration(AndroidAudioConfiguration(
        manageAudioFocus: true,
        androidAudioMode: AndroidAudioMode.inCommunication,
        androidAudioStreamType: AndroidAudioStreamType.voiceCall,
        androidAudioAttributesUsageType: AndroidAudioAttributesUsageType.voiceCommunication,
        androidAudioAttributesContentType: AndroidAudioAttributesContentType.speech,
        forceHandleAudioRouting: true,
      ));
    } catch (_) {}
    try {
      await Helper.setSpeakerphoneOn(speaker);
    } catch (_) {}
    // صوت المكالمة لأقصى درجة (STREAM_VOICE_CALL) — شكوى «الصوت واطي».
    await AudioBoost.maxCallVolume();
  }

  /// استنى جمع الـICE لحد ما يخلص أو لحد أقصى وقت — بدل انتظار ثابت طويل.
  /// بيرجع true لو جمع الـICE خلص فعلًا قبل المهلة. لو رجع false يبقى الـSDP
  /// ممكن يطلع من غير candidates — وده اللي بيمنع الصوت في الاتجاهين.
  Future<bool> _waitIce(RTCPeerConnection pc, int maxMs) async {
    if (pc.iceGatheringState == RTCIceGatheringState.RTCIceGatheringStateComplete) return true;
    final c = Completer<bool>();
    pc.onIceGatheringState = (s) {
      if (s == RTCIceGatheringState.RTCIceGatheringStateComplete && !c.isCompleted) c.complete(true);
    };
    final done = await Future.any<bool>([
      c.future,
      Future<void>.delayed(Duration(milliseconds: maxMs)).then((_) => false),
    ]);
    return done;
  }

  void _resetConnFlags() {
    _iceOk = false;
    _gotAudio = false;
    _audioGrace?.cancel();
    _audioGrace = null;
  }

  /// بنعلن «المكالمة شغالة» والعدّاد يبدأ بس لما الاتصال يتفتح **والصوت يوصل**.
  /// لو الصوت اتأخر أكتر من ٣ ثواني بعد الاتصال بنبدأ العدّاد برضه عشان
  /// الشاشة ما تفضلش معلّقة على «بيوصّل الصوت» للأبد.
  void _maybeMarkConnected() {
    if (!_iceOk) return;
    if (_gotAudio) {
      _markConnected();
      return;
    }
    _audioGrace ??= Timer(const Duration(seconds: 3), () {
      _audioGrace = null;
      if (_iceOk) _markConnected();
    });
  }

  /// عدّاد المكالمة يبدأ من صفر لحظة الاتصال الفعلي — مش من لحظة الرنة.
  void _markConnected() {
    if (state.phase == CallPhase.active) return;
    if (state.phase != CallPhase.connecting && state.phase != CallPhase.outgoing) return;
    _connectTimeout?.cancel();
    _connectTimeout = null;
    _audioGrace?.cancel();
    _audioGrace = null;
    state = state.copyWith(phase: CallPhase.active, status: 'مكالمة شغالة', seconds: 0);
    _setupAudio(speaker: state.speaker);
    _startTick();
    if (_poll == null) {
      _poll = Timer.periodic(const Duration(milliseconds: 2500), (_) => _pollState());
    }
  }

  /// مهلة الاتصال: لو الصوت مفتحش خلال 15 ثانية، نقول للمستخدم بصراحة
  /// بدل ما الشاشة تفضل «مكالمة شغالة» ومفيش صوت.
  void _startConnectTimeout() {
    _connectTimeout?.cancel();
    _connectTimeout = Timer(const Duration(seconds: 30), () {
      if (state.phase != CallPhase.connecting) return;
      final id = state.id;
      state = state.copyWith(
        phase: CallPhase.failed,
        status: 'الصوت مش واصل — الشبكة منعت الاتصال المباشر. جرّب شبكة تانية أو بيانات الموبايل',
      );
      _stop(keepState: true);
      if (id.isNotEmpty) {
        _api.post('/call/end', body: {'id': id, 'state': 'failed'}).catchError((_) => <String, dynamic>{});
      }
    });
  }

  Future<void> startOutgoing(String convId, String peerName) async {
    // الصوت بيتظبط في الخلفية — مش بنستناه قبل ما نبدأ (كان بيأخر أول ثانية).
    unawaited(_setupAudio(speaker: false));
    if (state.busy) return;
    state = CallState(
      phase: CallPhase.outgoing,
      convId: convId,
      peerName: peerName,
      status: 'جاري الاتصال…',
    );
    try {
      _candCount = 0;
      _resetConnFlags();
      // المايك ومسار الاتصال بيتجهزوا بالتوازي — بيوفّر ثانية تقريبًا.
      final cfgF = _iceConfig();
      final gumF = navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': false,
      });
      _pc = await createPeerConnection(await cfgF);
      _wire();
      _local = await gumF;
      for (final t in _local!.getTracks()) {
        await _pc!.addTrack(t, _local!);
      }
      await _pc!.setLocalDescription(await _pc!.createOffer());
      // جمع ICE قبل الإرسال (السيرفر بينقل SDP كامل، مفيش trickle):
      // بنستنى إشارة «خلص» وحد أقصى 1200 مللي بدل انتظار ثابت 2200.
      // مهلة قصيرة: لو الـcandidates جاهزة بنمشي على طول. لو لسه مفيش
      // candidates بنستنى شوية كمان بدل ما نبعت مكالمة ميتة.
      var iceOk = await _waitIce(_pc!, 1600);
      var sdp = (await _pc!.getLocalDescription())?.sdp ?? '';
      if (!_hasCandidate(sdp)) {
        iceOk = await _waitIce(_pc!, 2500);
        sdp = (await _pc!.getLocalDescription())?.sdp ?? '';
      }
      if (!iceOk) debugPrint('call: ICE gathering timed out on offer');
      if (sdp.isEmpty) throw Exception('تعذر تجهيز المكالمة');
      // ممنوع نبعت offer من غير candidates — كان بيطلع مكالمة ميتة من الأول.
      if (!_hasCandidate(sdp)) {
        throw Exception('الشبكة منعت تجهيز مسار الصوت — جرّب شبكة تانية أو بيانات الموبايل');
      }
      final res = await _api.post('/call/start', body: {'conversation_id': convId, 'sdp': sdp});
      final id = (res is Map ? res['id'] : null)?.toString() ?? '';
      if (id.isEmpty) throw Exception('مش عارف أبدأ المكالمة');
      state = state.copyWith(id: id, phase: CallPhase.connecting, status: 'بيرن…');
      _startTick();
      _poll = Timer.periodic(const Duration(milliseconds: 500), (_) => _pollOutgoing());
      // مهلة رنة 30 ثانية: بعدها «محدش رد» والمكالمة تتقفل.
      _ringTimeout?.cancel();
      _ringTimeout = Timer(const Duration(seconds: 60), () {
        if (state.phase != CallPhase.connecting) return;
        final cid = state.id;
        state = state.copyWith(phase: CallPhase.ended, status: 'محدش رد');
        _stop(keepState: true);
        if (cid.isNotEmpty) {
          _api.post('/call/end', body: {'id': cid, 'state': 'ended'}).catchError((_) => <String, dynamic>{});
        }
      });
    } catch (e) {
      state = state.copyWith(phase: CallPhase.failed, status: 'تعذر بدء المكالمة: $e');
      await _stop(keepState: true);
    }
  }

  /// عرض شاشة المكالمة الجاية فورًا من بيانات الـpush — قبل أي طلب شبكة.
  /// الشاشة كانت بتتأخر لأنها كانت بتستنى رد /call/incoming الأول.
  void primeIncoming(Map<String, dynamic> data) {
    if (state.busy) return;
    final conv = (data['conv'] ?? data['conversation_id'] ?? '').toString();
    if (conv.isEmpty) return;
    final id = (data['call_id'] ?? data['id'] ?? '').toString();
    final from = (data['caller'] ?? data['from'] ?? data['from_name'] ?? 'مكالمة واردة').toString();
    state = CallState(
      phase: CallPhase.incoming,
      id: id,
      convId: conv,
      peerName: from,
      status: 'مكالمة جاية',
    );
  }

  /// فحص وجود مكالمة جاية (بيتنادى عند فتح التطبيق أو الرجوع له فقط).
  /// تعبئة اسم الطرف التاني لو السيرفر مبعتهوش في حدث المكالمة.
  void setPeerName(String name) {
    final n = name.trim();
    if (n.isEmpty || n == state.peerName) return;
    state = state.copyWith(peerName: n);
  }

  Future<bool> checkIncoming() async {
    // لو عندنا مكالمة شغالة بمعرّف مش بنعمل حاجة؛ لكن لو الشاشة اتفتحت من
    // بيانات الإشعار والمعرّف لسه فاضي، لازم نسأل السيرفر يكمّله.
    if (state.busy && state.id.isNotEmpty) return false;
    try {
      final raw = await _api.getQuiet('/call/incoming');
      final call = raw is Map ? raw['call'] : null;
      if (call is! Map) return false;
      final conv = '${call['conversation_id'] ?? ''}';
      final id = '${call['id'] ?? ''}';
      if (conv.isEmpty || id.isEmpty) return false;
      state = CallState(
        phase: CallPhase.incoming,
        id: id,
        convId: conv,
        peerName: '${call['from_name'] ?? call['from_user'] ?? 'مكالمة واردة'}',
        status: 'مكالمة جاية',
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// الرد على مكالمة جاية: بنجيب الـoffer من /call/poll ونبعت الـanswer.
  Future<void> accept() async {
    unawaited(_setupAudio(speaker: state.speaker));
    // ممكن الضغط على «رد» ييجي والتطبيق لسه بيفتح — بنجيب تفاصيل المكالمة الأول.
    if (state.phase != CallPhase.incoming || state.id.isEmpty) {
      final ok = await checkIncoming();
      if (!ok) return;
    }
    final id = state.id;
    final conv = state.convId;
    state = state.copyWith(phase: CallPhase.connecting, status: 'بنجهّز الصوت…');
    try {
      // جلب الـoffer والمايك بالتوازي.
      final pollF = _api.get('/call/poll', query: {'id': id});
      final gumF = navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': false,
      });
      final raw = await pollF;
      final call = raw is Map ? raw['call'] : null;
      final offer = (call is Map ? call['offer'] : null)?.toString() ?? '';
      if (offer.isEmpty) throw Exception('المكالمة خلصت');
      _candCount = 0;
      _resetConnFlags();
      _pc = await createPeerConnection(await _iceConfig());
      _wire();
      await _pc!.setRemoteDescription(RTCSessionDescription(offer, 'offer'));
      _local = await gumF;
      for (final t in _local!.getTracks()) {
        await _pc!.addTrack(t, _local!);
      }
      await _pc!.setLocalDescription(await _pc!.createAnswer());
      var iceOk = await _waitIce(_pc!, 1600);
      var sdp = (await _pc!.getLocalDescription())?.sdp ?? '';
      if (!_hasCandidate(sdp)) {
        iceOk = await _waitIce(_pc!, 2500);
        sdp = (await _pc!.getLocalDescription())?.sdp ?? '';
      }
      if (!iceOk) debugPrint('call: ICE gathering timed out on answer');
      if (sdp.isEmpty) throw Exception('تعذر تجهيز الصوت');
      if (!_hasCandidate(sdp)) {
        throw Exception('الشبكة منعت تجهيز مسار الصوت — جرّب شبكة تانية');
      }
      await _api.post('/call/answer', body: {'id': id, 'sdp': sdp});
      // مش بنعلن «شغالة» غير لما الـICE يوصل فعلًا (شوف _markConnected).
      state = state.copyWith(status: 'بيوصّل الصوت…', convId: conv);
      _startConnectTimeout();
      _poll = Timer.periodic(const Duration(milliseconds: 2000), (_) => _pollState());
    } catch (e) {
      state = state.copyWith(phase: CallPhase.failed, status: 'تعذر الرد: $e');
      await _stop(keepState: true);
    }
  }

  /// رفض أو إنهاء.
  Future<void> hangup({bool decline = false}) async {
    var id = state.id;
    // رفض من شاشة القفل والتطبيق لسه بيفتح: نجيب معرّف المكالمة من السيرفر.
    if (id.isEmpty && (state.phase == CallPhase.idle || state.phase == CallPhase.incoming)) {
      try {
        await checkIncoming();
        id = state.id;
      } catch (_) {}
    }
    final wasRinging = state.phase == CallPhase.outgoing || state.phase == CallPhase.incoming;
    final next = wasRinging && decline ? 'declined' : 'ended';
    state = state.copyWith(
      phase: CallPhase.ended,
      status: decline ? 'تم رفض المكالمة' : 'المكالمة انتهت',
    );
    await _stop(keepState: true);
    if (id.isNotEmpty) {
      try {
        await _api.post('/call/end', body: {'id': id, 'state': next});
      } catch (_) {}
    }
  }

  void reset() => state = CallState.idle;


  void toggleMute() {
    final tracks = _local?.getAudioTracks() ?? const <MediaStreamTrack>[];
    final next = !state.muted;
    for (final t in tracks) {
      t.enabled = !next;
    }
    state = state.copyWith(muted: next);
  }

  Future<void> toggleSpeaker() async {
    final next = !state.speaker;
    try {
      await Helper.setSpeakerphoneOn(next);
    } catch (_) {}
    state = state.copyWith(speaker: next);
  }

  /// بعد إنهاء المكالمة: رجّع الصوت للمسار العادي.
  Future<void> _restoreAudio() async {
    try {
      await Helper.setSpeakerphoneOn(false);
    } catch (_) {}
    try {
      await Helper.clearAndroidCommunicationDevice();
    } catch (_) {}
  }

  void _wire() {
    final pc = _pc;
    if (pc == null) return;
    pc.onTrack = (RTCTrackEvent e) {
      if (e.streams.isNotEmpty) _remote = e.streams.first;
      if (e.track.kind == 'audio') {
        // الصوت البعيد وصل: نعيد تثبيت مسار الصوت دلوقتي (مش قبل الاتصال).
        _gotAudio = true;
        state = state.copyWith(remoteAudio: true);
        _setupAudio(speaker: state.speaker);
        _maybeMarkConnected();
      }
    };
    pc.onIceCandidate = (RTCIceCandidate c) {
      if ((c.candidate ?? '').isNotEmpty) _candCount++;
    };
    pc.onIceConnectionState = (RTCIceConnectionState s) {
      final label = s.name.replaceFirst('RTCIceConnectionState', '');
      state = state.copyWith(ice: _candCount > 0 ? '$label · $_candCount' : label);
      if (s == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          s == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        // الاتصال فتح — بس العدّاد ما يبدأش غير لما الصوت يوصل كمان.
        _iceOk = true;
        _setupAudio(speaker: state.speaker);
        _maybeMarkConnected();
      }
      if (s == RTCIceConnectionState.RTCIceConnectionStateFailed ||
          s == RTCIceConnectionState.RTCIceConnectionStateDisconnected) {
        state = state.copyWith(
          phase: CallPhase.failed,
          status: 'تعذّر الاتصال المباشر — جرّب شبكة تانية أو بيانات الموبايل',
        );
        final id = state.id;
        _stop(keepState: true);
        if (id.isNotEmpty) {
          _api.post('/call/end', body: {'id': id, 'state': 'failed'}).catchError((_) => <String, dynamic>{});
        }
      }
    };
  }

  void _startTick() {
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      // العدّاد للمكالمة الشغالة بس — مش وقت الرنة.
      if (state.phase == CallPhase.active) {
        state = state.copyWith(seconds: state.seconds + 1);
      }
    });
  }

  Future<void> _pollOutgoing() async {
    final id = state.id;
    if (id.isEmpty) return;
    try {
      final raw = await _api.get('/call/poll', query: {'id': id});
      final call = raw is Map ? raw['call'] : null;
      if (call is! Map) return;
      final st = '${call['state'] ?? ''}';
      final answer = (call['answer'] ?? '').toString();
      if (st == 'accepted' && answer.isNotEmpty && _pc != null) {
        final desc = await _pc!.getRemoteDescription();
        if (desc == null) {
          await _pc!.setRemoteDescription(RTCSessionDescription(answer, 'answer'));
        }
        _poll?.cancel();
        state = state.copyWith(status: 'بيوصّل الصوت…');
        _startConnectTimeout();
        _poll = Timer.periodic(const Duration(milliseconds: 1200), (_) => _pollState());
      } else if (st == 'declined') {
        state = state.copyWith(phase: CallPhase.ended, status: 'الطرف التاني رفض المكالمة');
        await _stop(keepState: true);
      } else if (st == 'ended' || st == 'failed') {
        state = state.copyWith(phase: CallPhase.ended, status: 'المكالمة انتهت');
        await _stop(keepState: true);
      }
    } catch (_) {}
  }

  Future<void> _pollState() async {
    final id = state.id;
    if (id.isEmpty) return;
    try {
      final raw = await _api.get('/call/poll', query: {'id': id});
      final call = raw is Map ? raw['call'] : null;
      if (call is! Map) return;
      final st = '${call['state'] ?? ''}';
      if (st == 'ended' || st == 'declined' || st == 'failed') {
        state = state.copyWith(phase: CallPhase.ended, status: 'المكالمة انتهت');
        await _stop(keepState: true);
      }
    } catch (_) {}
  }

  Future<void> _stop({bool keepState = false}) async {
    // اقفل شاشة/إشعار المكالمة (CallKit + الإشعار المحلي) لو لسه ظاهر.
    unawaited(endCallNotification(state.id, state.convId));
    await _restoreAudio();
    _poll?.cancel();
    _poll = null;
    _tick?.cancel();
    _tick = null;
    _ringTimeout?.cancel();
    _ringTimeout = null;
    _connectTimeout?.cancel();
    _connectTimeout = null;
    _resetConnFlags();
    try {
      final tracks = _local?.getTracks() ?? const <MediaStreamTrack>[];
      for (final t in tracks) {
        await t.stop();
      }
      await _local?.dispose();
    } catch (_) {}
    _local = null;
    try {
      await _remote?.dispose();
    } catch (_) {}
    _remote = null;
    try {
      await _pc?.close();
    } catch (_) {}
    _pc = null;
    if (!keepState) state = CallState.idle;
  }
}

final callControllerProvider = NotifierProvider<CallController, CallState>(CallController.new);
