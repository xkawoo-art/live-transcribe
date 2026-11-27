import 'dart:async';
import 'dart:typed_data';

import 'package:whisper_ggml/whisper_ggml.dart';

import '../core/settings.dart';
import 'speech_engine.dart';

/// 本機 whisper.cpp，完全離線。第一次用會自動下載模型。
class WhisperEngine implements SpeechEngine {
  WhisperEngine({required this.language, required this.size});

  final SpeechLanguage language;
  final WhisperSize size;

  final WhisperController _controller = WhisperController();
  final StreamController<String> _out = StreamController<String>.broadcast();
  WhisperLiveSession? _session;
  StreamSubscription<String>? _sub;
  String _latest = '';

  @override
  String get label => '本機 Whisper ${size.name}';

  @override
  Stream<String> get transcript => _out.stream;

  WhisperModel get _model => switch (size) {
        WhisperSize.base => WhisperModel.base,
        WhisperSize.small => WhisperModel.small,
        WhisperSize.medium => WhisperModel.medium,
      };

  @override
  Future<void> start(Stream<Uint8List> pcm16) async {
    final session = await _controller.transcribeLive(
      model: _model,
      pcm16Stream: pcm16,
      lang: language.whisperCode,
      initialPrompt: language.prompt,
      suppressNonSpeechTokens: true,
    );
    _session = session;
    _sub = session.partials.listen((text) {
      _latest = text.trim();
      _out.add(_latest);
    });
  }

  @override
  Future<String> stop() async {
    final session = _session;
    _session = null;
    if (session != null) {
      try {
        _latest = (await session.stop()).trim();
        _out.add(_latest);
      } catch (_) {}
    }
    await _sub?.cancel();
    await _out.close();
    return _latest;
  }
}
