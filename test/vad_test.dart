import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:live_transcribe/core/settings.dart';
import 'package:live_transcribe/speech/cloud_speech_engine.dart';

Uint8List _audio(double seconds, double amp) {
  final n = (16000 * seconds).round();
  final b = ByteData(n * 2);
  final r = Random(1);
  for (var i = 0; i < n; i++) {
    final v = amp * sin(2 * pi * 220 * i / 16000) + 0.001 * (r.nextDouble() - 0.5);
    b.setInt16(i * 2, (v * 32767).round().clamp(-32768, 32767), Endian.little);
  }
  return b.buffer.asUint8List();
}

void main() {
  test('splits speech into sentences on pauses', () async {
    final engine = CloudSpeechEngine(source: SpeechSource.openAI, apiKey: 'x', language: SpeechLanguage.english);
    var n = 0;
    engine.transcribeOverride = (wav) async => 'sentence ${++n} (${wav.length})';
    final got = <String>[];
    final times = <Duration>[];
    engine.onSentence = (t, s, e) {
      got.add(t);
      times.add(s);
    };
    final ctrl = StreamController<Uint8List>();
    await engine.start(ctrl.stream);
    for (final chunk in [
      _audio(1, 0), _audio(1.5, 0.2), _audio(1, 0), _audio(2, 0.2), _audio(0.1, 0.2), _audio(1, 0), _audio(0.1, 0.3), _audio(1, 0),
    ]) {
      // 分細塊送，好似真嘅咪咁。
      for (var i = 0; i < chunk.length; i += 3200) {
        ctrl.add(Uint8List.sublistView(chunk, i, min(i + 3200, chunk.length)));
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final text = await engine.stop();
    expect(got.length, 2, reason: got.join(' | '));
    expect(times.first.inMilliseconds, inInclusiveRange(600, 1100));
    expect(text.split('\n').length, 2);
  });
}
