import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../core/settings.dart';
import 'speech_engine.dart';
import 'wav.dart';

/// 雲端語音轉文字：每隔幾秒將一段音訊送去 ChatGPT（OpenAI）或 Gemini。
/// 段落之間可能切斷一兩個字，係原型嘅已知限制。
class CloudSpeechEngine implements SpeechEngine {
  CloudSpeechEngine({
    required this.source,
    required this.apiKey,
    required this.language,
    this.geminiModel = 'gemini-2.5-flash',
    this.chunkSeconds = 8,
  });

  final SpeechSource source;
  final String apiKey;
  final SpeechLanguage language;
  final String geminiModel;
  final int chunkSeconds;

  final StreamController<String> _out = StreamController<String>.broadcast();
  final BytesBuilder _buffer = BytesBuilder(copy: false);
  final List<Future<void>> _pending = [];
  StreamSubscription<Uint8List>? _sub;
  Future<void> _queue = Future.value();
  String _text = '';

  /// 最近一次出錯嘅訊息，畫面會顯示。
  String? lastError;

  @override
  String get label => source == SpeechSource.openAI ? 'ChatGPT 語音' : 'Gemini 語音';

  @override
  Stream<String> get transcript => _out.stream;

  int get _chunkBytes => 16000 * 2 * chunkSeconds;

  @override
  Future<void> start(Stream<Uint8List> pcm16) async {
    _sub = pcm16.listen((bytes) {
      _buffer.add(bytes);
      if (_buffer.length >= _chunkBytes) _flush();
    });
  }

  void _flush() {
    if (_buffer.isEmpty) return;
    final chunk = _buffer.takeBytes();
    // 太靜就唔送，慳錢兼避免模型亂作字。
    if (pcm16Rms(chunk) < 0.004) return;
    // 逐段排隊送，保持次序。
    final job = _queue = _queue.then((_) async {
      try {
        final piece = (await _transcribe(pcm16ToWav(chunk))).trim();
        if (piece.isNotEmpty) {
          _text = _text.isEmpty ? piece : '$_text\n$piece';
          if (!_out.isClosed) _out.add(_text);
        }
        lastError = null;
      } catch (e) {
        lastError = e.toString();
      }
    });
    _pending.add(job);
  }

  Future<String> _transcribe(Uint8List wav) {
    return source == SpeechSource.openAI ? _openAI(wav) : _gemini(wav);
  }

  Future<String> _openAI(Uint8List wav) async {
    final req = http.MultipartRequest('POST', Uri.parse('https://api.openai.com/v1/audio/transcriptions'))
      ..headers['Authorization'] = 'Bearer $apiKey'
      ..fields['model'] = 'gpt-4o-transcribe'
      ..files.add(http.MultipartFile.fromBytes('file', wav, filename: 'chunk.wav'));
    if (language.prompt != null) req.fields['prompt'] = language.prompt!;
    // 中文同自動偵測唔指定語言，其他語言（英、法、德、西、越、印尼、馬來）就指定。
    if (language.whisperCode != 'zh' && language.whisperCode != 'auto') {
      req.fields['language'] = language.whisperCode;
    }
    final res = await http.Response.fromStream(await req.send());
    if (res.statusCode != 200) {
      throw Exception('OpenAI 語音錯誤 ${res.statusCode}: ${res.body}');
    }
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return j['text'] as String? ?? '';
  }

  Future<String> _gemini(Uint8List wav) async {
    final prompt = '請將呢段錄音逐字轉寫成文字，只輸出轉寫內容，唔好加解釋。'
        '${language.prompt ?? ''}如果冇人講嘢，就輸出空白。';
    final res = await http.post(
      Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$geminiModel:generateContent'),
      headers: {'x-goog-api-key': apiKey, 'content-type': 'application/json'},
      body: jsonEncode({
        'contents': [
          {
            'role': 'user',
            'parts': [
              {
                'inline_data': {'mime_type': 'audio/wav', 'data': base64Encode(wav)},
              },
              {'text': prompt},
            ],
          },
        ],
      }),
    );
    if (res.statusCode != 200) {
      throw Exception('Gemini 語音錯誤 ${res.statusCode}: ${res.body}');
    }
    return _geminiText(utf8.decode(res.bodyBytes));
  }

  @override
  Future<String> stop() async {
    await _sub?.cancel();
    _flush();
    await Future.wait(_pending);
    await _out.close();
    return _text;
  }
}

String _geminiText(String body) {
  final j = jsonDecode(body) as Map<String, dynamic>;
  final candidates = j['candidates'] as List? ?? [];
  if (candidates.isEmpty) return '';
  final parts = ((candidates.first as Map)['content'] as Map?)?['parts'] as List? ?? [];
  return parts.map((p) => (p as Map)['text'] ?? '').join();
}
