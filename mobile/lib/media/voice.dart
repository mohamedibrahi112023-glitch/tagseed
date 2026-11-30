import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../api/api.dart';

enum SpeakState { loading, playing }

/// قراءة الردود بصوت. الصوت بيتولّد على الخادم (نفس الويب) علشان العربي يتقري صح على أي جهاز.
/// صوت واحد بس في نفس الوقت: أي قراءة جديدة بتوقف اللي قبلها.
class Speaker {
  Speaker(this.api) {
    _player.onPlayerComplete.listen((_) => _finish(true));
  }

  final Api api;
  final AudioPlayer _player = AudioPlayer();

  /// النص اللي بيتقري دلوقتي وحالته، أو null
  final ValueNotifier<(String, SpeakState)?> now = ValueNotifier(null);
  Completer<bool>? _done;

  void _finish(bool completed) {
    now.value = null;
    final d = _done;
    _done = null;
    if (d != null && !d.isCompleted) d.complete(completed);
  }

  /// بيرجع true لو الصوت خلص لآخره، وfalse لو اتوقف أو اتبدّل بصوت تاني
  Future<bool> speak(String text) async {
    await stop();
    final done = _done = Completer<bool>();
    now.value = (text, SpeakState.loading);
    try {
      final bytes = await api.speech(text);
      if (!identical(_done, done)) return false; // اتلغى وإحنا بنحمّل
      now.value = (text, SpeakState.playing);
      await _player.play(BytesSource(bytes, mimeType: 'audio/wav'));
    } catch (_) {
      if (identical(_done, done)) _finish(false);
      rethrow;
    }
    return done.future;
  }

  Future<void> stop() async {
    _finish(false);
    await _player.stop();
  }

  bool isSpeaking(String text) => now.value?.$1 == text;
}

/// تسجيل رسالة صوتية: WAV أحادي 16kHz، الصيغة اللي النموذج بيفهمها، وصغيرة كفاية لحدود الخادم.
class VoiceRecorder {
  final AudioRecorder _rec = AudioRecorder();

  /// أقصى مدة: 90 ثانية ≈ 2.9 ميجا، تحت حد الملف على الخادم (3 ميجا)
  static const maxDuration = Duration(seconds: 90);

  Future<bool> start() async {
    if (!await _rec.hasPermission()) return false;
    final dir = kIsWeb ? '' : '${(await getTemporaryDirectory()).path}/';
    await _rec.start(
      const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1),
      path: '${dir}tagseed_voice_${DateTime.now().millisecondsSinceEpoch}.wav',
    );
    return true;
  }

  Future<Uint8List?> stop() async {
    final path = await _rec.stop();
    if (path == null) return null;
    return XFile(path).readAsBytes();
  }

  Future<void> cancel() => _rec.cancel();

  Future<void> dispose() => _rec.dispose();
}
