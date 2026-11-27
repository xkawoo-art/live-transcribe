import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:whisper_ggml/whisper_ggml.dart';

import '../core/settings.dart';
import 'speech_engine.dart';

/// 本機 whisper.cpp，完全離線。第一次用會自動下載模型。
class WhisperEngine implements SpeechEngine {
  WhisperEngine({required this.language, required this.size, this.onDownloadProgress});

  final SpeechLanguage language;
  final WhisperSize size;

  /// 下載語音模型嘅進度（0 至 1）。已經有模型就唔會叫。
  final void Function(double progress)? onDownloadProgress;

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

  /// 即時模式唔會自動下載模型，所以要自己先下載（一路寫入檔案，顯示進度）。
  Future<String> _ensureModel() async {
    final path = await _controller.getPath(_model);
    final file = File(path);
    if (await file.exists() && await file.length() > 1000000) return path;

    final tmp = File('$path.part');
    final client = http.Client();
    try {
      final res = await client.send(http.Request('GET', _model.modelUri));
      if (res.statusCode != 200) {
        throw Exception('下載語音模型失敗（HTTP ${res.statusCode}）。請檢查網絡再試。');
      }
      final total = res.contentLength ?? 0;
      var received = 0;
      final sink = tmp.openWrite();
      try {
        await for (final chunk in res.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) onDownloadProgress?.call(received / total);
        }
      } finally {
        await sink.close();
      }
      if (total > 0 && received < total) {
        throw Exception('語音模型下載唔完整，請再試。');
      }
      await file.parent.create(recursive: true);
      await tmp.rename(path);
      onDownloadProgress?.call(1);
      return path;
    } finally {
      client.close();
    }
  }

  @override
  Future<void> start(Stream<Uint8List> pcm16) async {
    final modelPath = await _ensureModel();
    final session = await _controller.transcribeLive(
      modelPath: modelPath,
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
