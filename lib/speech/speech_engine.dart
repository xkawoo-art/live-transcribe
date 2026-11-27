import 'dart:async';
import 'dart:typed_data';

/// 所有「聽」嘅引擎都用同一個介面：
/// 餵入 16 kHz 單聲道 PCM16 音訊，輸出「到目前為止嘅全文」。
abstract class SpeechEngine {
  String get label;

  /// 每次有更新就送出到目前為止嘅完整逐字稿（唔係增量）。
  Stream<String> get transcript;

  Future<void> start(Stream<Uint8List> pcm16);

  /// 停止並回傳最後完整逐字稿。
  Future<String> stop();
}
