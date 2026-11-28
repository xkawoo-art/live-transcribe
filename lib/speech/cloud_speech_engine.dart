import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../ai/cloud_providers.dart';
import '../core/settings.dart';
import '../core/usage.dart';
import 'speech_engine.dart';
import 'wav.dart';

/// 雲端語音轉文字：偵測到每講完一句（停低一陣），就將嗰句送去 ChatGPT（OpenAI）或 Gemini。
class CloudSpeechEngine implements SpeechEngine {
  CloudSpeechEngine({
    required this.source,
    required this.apiKey,
    required this.language,
    this.geminiModel = 'gemini-2.5-flash',
    this.openAIModel = 'gpt-4o-transcribe',
    this.meetingLanguages = const [],
  });

  final SpeechSource source;
  final String apiKey;
  final SpeechLanguage language;
  final String geminiModel;
  String openAIModel;

  /// 自動偵測時，會議可能出現嘅語言。
  final List<SpeechLanguage> meetingLanguages;

  /// 自動偵測時只得一種語言，就直接指定。
  SpeechLanguage get _effectiveLanguage =>
      language == SpeechLanguage.auto && meetingLanguages.length == 1 ? meetingLanguages.first : language;

  /// 俾聽寫模型嘅提示：會議可能有咩語言、中文用繁體。
  String? get _prompt {
    final l = _effectiveLanguage;
    if (l != SpeechLanguage.auto) return l.prompt;
    if (meetingLanguages.isEmpty) return null;
    final names = meetingLanguages.map((m) => m.label).join('、');
    final chinese = meetingLanguages.any((m) => m.whisperCode == 'zh')
        ? '中文用繁體中文書寫，廣東話保留口語。'
        : '';
    return '呢段會議錄音可能有以下語言：$names。請用講者原本嘅語言逐字轉寫，唔好翻譯。$chinese';
  }

  /// 揀咗嘅聽寫模型用唔到時自動轉用呢個。
  static const String fallbackModel = 'gpt-4o-transcribe';

  /// 自動轉咗模型時嘅提示。
  void Function(String message)? onNotice;

  final StreamController<String> _out = StreamController<String>.broadcast();
  final List<Future<void>> _pending = [];
  StreamSubscription<Uint8List>? _sub;
  Future<void> _queue = Future.value();
  String _text = '';

  /// 每講完一句（停低大約 0.6 秒）就叫一次：文字、開始時間、結束時間。
  void Function(String text, Duration start, Duration end)? onSentence;

  /// 有人講緊嘢／停咗。
  void Function(bool speaking)? onSpeaking;

  /// 送去雲端出錯。
  void Function(String error)? onError;

  /// 最近一次出錯嘅訊息。
  String? lastError;

  // ---- 簡單嘅人聲偵測（VAD）----
  static const int _sampleRate = 16000;
  static const int _frameBytes = 640; // 20 毫秒
  static const int _preRollFrames = 15; // 開始講之前保留 0.3 秒
  static const int _endSilenceFrames = 30; // 靜咗 0.6 秒當一句講完
  static const int _maxFrames = 600; // 一句最長 12 秒

  final BytesBuilder _carry = BytesBuilder(copy: true);
  final List<Uint8List> _preRoll = [];
  final BytesBuilder _sentence = BytesBuilder(copy: false);
  int _sentenceFrames = 0;
  int _voicedFrames = 0;
  int _silentRun = 0;
  int _framesSeen = 0;
  int _sentenceStartFrame = 0;
  bool _inSpeech = false;
  double _noiseFloor = 0.003;

  Duration _frameTime(int frames) => Duration(milliseconds: frames * 20);

  @override
  String get label => source == SpeechSource.openAI ? 'ChatGPT 語音（$openAIModel）' : 'Gemini 語音';

  @override
  Stream<String> get transcript => _out.stream;

  @override
  Future<void> start(Stream<Uint8List> pcm16) async {
    _sub = pcm16.listen(_onAudio);
  }

  void _onAudio(Uint8List bytes) {
    _carry.add(bytes);
    if (_carry.length < _frameBytes) return;
    final all = _carry.takeBytes();
    var offset = 0;
    while (all.length - offset >= _frameBytes) {
      _onFrame(Uint8List.sublistView(all, offset, offset + _frameBytes));
      offset += _frameBytes;
    }
    if (offset < all.length) _carry.add(Uint8List.sublistView(all, offset));
  }

  void _onFrame(Uint8List frame) {
    _framesSeen++;
    final rms = pcm16Rms(frame);
    final threshold = (_noiseFloor * 3).clamp(0.006, 0.05);
    final voiced = rms > threshold;
    if (!_inSpeech && !voiced) {
      // 慢慢跟住背景噪音調整。
      _noiseFloor = _noiseFloor * 0.98 + rms * 0.02;
    }

    if (!_inSpeech) {
      _preRoll.add(Uint8List.fromList(frame));
      if (_preRoll.length > _preRollFrames) _preRoll.removeAt(0);
      if (voiced) {
        _inSpeech = true;
        _sentenceStartFrame = _framesSeen - _preRoll.length;
        for (final f in _preRoll) {
          _sentence.add(f);
        }
        _sentenceFrames = _preRoll.length;
        _voicedFrames = 1;
        _silentRun = 0;
        _preRoll.clear();
        onSpeaking?.call(true);
      }
      return;
    }

    _sentence.add(Uint8List.fromList(frame));
    _sentenceFrames++;
    if (voiced) {
      _voicedFrames++;
      _silentRun = 0;
    } else {
      _silentRun++;
    }
    if (_silentRun >= _endSilenceFrames || _sentenceFrames >= _maxFrames) {
      _endSentence();
    }
  }

  void _endSentence() {
    if (!_inSpeech) return;
    _inSpeech = false;
    onSpeaking?.call(false);
    final chunk = _sentence.takeBytes();
    final start = _frameTime(_sentenceStartFrame);
    final end = _frameTime(_sentenceStartFrame + _sentenceFrames);
    final voiced = _voicedFrames;
    _sentenceFrames = 0;
    _voicedFrames = 0;
    _silentRun = 0;
    // 太短（少過 0.3 秒有聲）多數係雜音，唔送，慳錢兼避免模型亂作字。
    if (voiced < 15) return;
    _send(chunk, start, end);
  }

  void _send(Uint8List chunk, Duration start, Duration end) {
    if (source == SpeechSource.openAI) {
      UsageMeter.instance.addAudio(chunk.length / (_sampleRate * 2), openAIModel);
    }
    // 可以同時送幾句，但係按次序出字。
    final result = _transcribe(pcm16ToWav(chunk, sampleRate: _sampleRate)).then((t) => t.trim(), onError: (Object e) {
      lastError = e.toString();
      onError?.call(lastError!);
      return '';
    });
    final job = _queue = _queue.then((_) async {
      final piece = _clean(await result);
      if (piece.isEmpty) return;
      _text = _text.isEmpty ? piece : '$_text\n$piece';
      if (!_out.isClosed) _out.add(_text);
      onSentence?.call(piece, start, end);
    });
    _pending.add(job);
  }

  /// 模型喺好靜或者雜音時有時會作出呢類句子，過濾走。
  static String _clean(String t) {
    const junk = ['謝謝觀看', '多謝收看', '字幕由', 'Thank you for watching', 'Thanks for watching', '請不吝點贊'];
    if (junk.any(t.contains) && t.length < 30) return '';
    return t;
  }

  /// 測試用：唔送雲端，直接回傳文字。
  Future<String> Function(Uint8List wav)? transcribeOverride;

  Future<String> _transcribe(Uint8List wav) {
    if (transcribeOverride != null) return transcribeOverride!(wav);
    return source == SpeechSource.openAI ? _openAI(wav) : _gemini(wav);
  }

  Future<String> _openAI(Uint8List wav) async {
    final req = http.MultipartRequest('POST', Uri.parse('https://api.openai.com/v1/audio/transcriptions'))
      ..headers['Authorization'] = 'Bearer $apiKey'
      ..fields['model'] = openAIModel
      ..files.add(http.MultipartFile.fromBytes('file', wav, filename: 'chunk.wav'));
    final lang = _effectiveLanguage;
    final prompt = _prompt;
    if (prompt != null) req.fields['prompt'] = prompt;
    // 中文同自動偵測唔指定語言，其他語言（英、韓、法、德、西、越、印尼、馬來）就指定。
    if (lang.whisperCode != 'zh' && lang.whisperCode != 'auto') {
      req.fields['language'] = lang.whisperCode;
    }
    final res = await http.Response.fromStream(await req.send());
    if ((res.statusCode == 404 || res.statusCode == 400) && openAIModel != fallbackModel) {
      final body = utf8.decode(res.bodyBytes);
      if (res.statusCode == 404 || body.contains('model')) {
        onNotice?.call('聽寫模型「$openAIModel」用唔到，已自動轉用 $fallbackModel。請去設定揀過。');
        openAIModel = fallbackModel;
        return _openAI(wav);
      }
    }
    if (res.statusCode != 200) {
      throw Exception('OpenAI 語音錯誤 ${res.statusCode}：${openAIErrorMessage(utf8.decode(res.bodyBytes))}');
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
    _endSentence();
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
