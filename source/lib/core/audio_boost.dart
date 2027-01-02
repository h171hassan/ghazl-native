import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// تحكم مباشر في صوت المكالمة عن طريق MethodChannel في MainActivity:
/// مستوى STREAM_VOICE_CALL على الماكس + وضع MODE_IN_COMMUNICATION.
class AudioBoost {
  static const _ch = MethodChannel('ghazl/audio');

  /// يرفع صوت المكالمة لأقصى درجة. بيتنادى عند بدء المكالمة وبعد أي تغيير مسار.
  static Future<void> maxCallVolume() async {
    try {
      await _ch.invokeMethod('maxCallVolume');
    } catch (e) {
      debugPrint('audio boost skipped: $e');
    }
  }
}
