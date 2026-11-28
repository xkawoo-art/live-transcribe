import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';

import '../ai/prompts.dart';
import '../ai/cloud_providers.dart';
import '../ai/provider_factory.dart';
import '../ai/text_provider.dart';
import '../core/models.dart';
import '../core/settings.dart';
import '../core/store.dart';
import '../core/usage.dart';
import '../core/wav_writer.dart';
import '../speech/cloud_speech_engine.dart';
import '../speech/speech_engine.dart';

enum LiveState { idle, starting, recording, finishing, done }

/// 一次即時錄音：錄音 → 轉文字 → 定時更新重點 → 停止後出總結。
class LiveController extends ChangeNotifier {
  LiveController({RecordingStore? store}) : _store = store ?? RecordingStore();

  final RecordingStore _store;
  final AudioRecorder _recorder = AudioRecorder();

  LiveState state = LiveState.idle;
  String status = '';
  String? error;
  String? aiWarning;
  double? modelDownload;
  double? speechDownload;

  String transcript = '';
  final List<TranscriptSegment> segments = [];
  KeyPoints keyPoints = KeyPoints();
  String summary = '';
  Duration elapsed = Duration.zero;
  Recording? saved;

  AppSettings? _settings;
  SpeechEngine? _engine;
  TextProvider? _ai;
  StreamSubscription<String>? _transcriptSub;
  Timer? _clock;
  Timer? _segmentTimer;
  Timer? _analysisTimer;
  final Stopwatch _watch = Stopwatch();
  DateTime _startedAt = DateTime.now();
  final String _id = const Uuid().v4();
  WavWriter? _wav;

  int _committedLen = 0;
  Duration _lastCommitAt = Duration.zero;
  int _analyzedLen = 0;
  bool _analyzing = false;
  bool _sentenceMode = false;
  bool _speaking = false;

  String get speechLabel => _engine?.label ?? '';
  String get aiLabel => _ai?.label ?? '';

  /// 雲端模式先有費用。
  bool get showsCost => _sentenceMode;
  String get costLabel => UsageMeter.instance.label;

  void dismissWarning() => _set(() => aiWarning = null);
  void dismissError() => _set(() => error = null);

  void _checkNotice() {
    final ai = _ai;
    if (ai is OpenAIResponsesProvider && ai.notice != null) {
      aiWarning = ai.notice;
      ai.notice = null;
    }
  }

  /// 已轉寫但未落段嘅文字（畫面用灰色顯示）。
  String get pendingText {
    if (_sentenceMode) return _speaking ? '（聽緊…）' : '';
    return transcript.length > _committedLen ? transcript.substring(_committedLen).trim() : '';
  }

  void _set(void Function() f) {
    f();
    notifyListeners();
  }

  Future<void> start() async {
    if (state != LiveState.idle) return;
    _set(() {
      state = LiveState.starting;
      status = '準備緊…';
      error = null;
    });
    try {
      final s = _settings = await AppSettings.load();
      UsageMeter.instance.reset();
      if (!await _recorder.hasPermission()) {
        throw SetupException('冇咪高峰權限。請喺系統設定入面容許呢個 App 用咪高峰。');
      }
      final engine = _engine = await ProviderFactory.speech(s, onDownloadProgress: (p) => _set(() {
            speechDownload = p;
            status = p < 1 ? '下載語音模型 ${(p * 100).toStringAsFixed(0)}%（只係第一次）' : '載入語音模型中…';
          }));

      // AI 未設定好都照樣可以錄音同轉文字，只係冇重點分析。
      try {
        _ai = await ProviderFactory.text(s, onDownloadProgress: (p) => _set(() => modelDownload = p));
      } on SetupException catch (e) {
        aiWarning = e.message;
      }

      _set(() => status = '載入語音模型中（第一次會下載，要等一陣）…');
      final Stream<Uint8List> pcm = (await _recorder.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
      )))
          .asBroadcastStream();
      // 同時將錄音存落檔（WAV），之後可以重聽同匯出。
      try {
        final wav = _wav = await WavWriter.open((await _store.audioFile(_id)).path);
        pcm.listen(wav.add);
      } catch (_) {
        _wav = null;
      }
      _startedAt = DateTime.now();
      _watch
        ..reset()
        ..start();
      if (engine is CloudSpeechEngine) {
        // 雲端：每講完一句就出字，即刻翻譯。
        _sentenceMode = true;
        engine.onSentence = _onSentence;
        engine.onSpeaking = (v) => _set(() => _speaking = v);
        engine.onError = (e) => _set(() => aiWarning = '語音轉文字失敗：$e');
        engine.onNotice = (m) => _set(() => aiWarning = m);
      }
      await engine.start(pcm);
      if (!_sentenceMode) {
        _transcriptSub = engine.transcript.listen((t) => _set(() => transcript = t));
      }

      _clock = Timer.periodic(const Duration(seconds: 1), (_) => _set(() => elapsed = _watch.elapsed));
      if (!_sentenceMode) {
        _segmentTimer = Timer.periodic(const Duration(seconds: 10), (_) => _commitSegment());
      }
      _analysisTimer = Timer.periodic(Duration(seconds: s.analysisSeconds.clamp(20, 600)), (_) => _analyze());
      _set(() {
        state = LiveState.recording;
        status = '聽緊…';
      });
    } catch (e) {
      await _recorder.stop().catchError((_) => null);
      _set(() {
        state = LiveState.idle;
        status = '';
        error = e.toString();
      });
    }
  }

  void _onSentence(String text, Duration start, Duration end) {
    final seg = TranscriptSegment(start: start, end: end, text: text);
    _set(() {
      if (aiWarning != null && aiWarning!.startsWith('語音轉文字失敗')) aiWarning = null;
      segments.add(seg);
      transcript = transcript.isEmpty ? text : '$transcript\n$text';
      _committedLen = transcript.length;
    });
    _translate(seg);
  }

  static Map<String, String> _parseTranslations(String reply, List<TranslationTarget> targets) {
    final start = reply.indexOf('{');
    final end = reply.lastIndexOf('}');
    if (start >= 0 && end > start) {
      try {
        final j = jsonDecode(reply.substring(start, end + 1));
        if (j is Map) {
          return {
            for (final t in targets)
              if (j[t.label] != null) t.label: j[t.label].toString().trim(),
          };
        }
      } catch (_) {}
    }
    return {targets.first.label: reply.trim()};
  }

  void _commitSegment() {
    if (transcript.length < _committedLen) _committedLen = transcript.length;
    final fresh = transcript.substring(_committedLen).trim();
    if (fresh.isEmpty) return;
    final seg = TranscriptSegment(start: _lastCommitAt, end: _watch.elapsed, text: fresh);
    _committedLen = transcript.length;
    _lastCommitAt = _watch.elapsed;
    _set(() => segments.add(seg));
    _translate(seg);
  }

  Future<void> _translate(TranscriptSegment seg) async {
    final s = _settings;
    final ai = _ai;
    if (s == null || ai == null) return;
    final targets = s.effectiveTargets;
    if (targets.isEmpty) return;
    try {
      _set(() => seg.translation = '');
      Map<String, String> result;
      if (targets.length == 1) {
        final t = await ai.complete(
            system: Prompts.translateSystem(targets.first, counterpart: s.counterpart), user: seg.text);
        result = {targets.first.label: t.trim()};
      } else {
        final reply = await ai.complete(system: Prompts.translateMultiSystem(targets), user: seg.text);
        result = _parseTranslations(reply, targets);
      }
      _set(() {
        seg.setTranslations(result);
        _checkNotice();
      });
    } catch (e) {
      _set(() {
        seg.translation = null;
        aiWarning = '翻譯失敗：$e';
      });
    }
  }

  Future<void> _analyze({bool force = false}) async {
    final ai = _ai;
    if (ai == null || _analyzing) return;
    if (transcript.length < _analyzedLen) _analyzedLen = 0;
    var fresh = transcript.substring(_analyzedLen).trim();
    if (fresh.isEmpty || (!force && fresh.length < 20)) return;
    if (fresh.length > ai.maxInputChars) fresh = fresh.substring(fresh.length - ai.maxInputChars);
    _analyzing = true;
    final upTo = transcript.length;
    try {
      final reply = await ai.complete(system: Prompts.keyPointsSystem, user: Prompts.keyPointsUser(keyPoints, fresh));
      final parsed = KeyPoints.tryParse(reply);
      _set(() {
        if (parsed != null) keyPoints = parsed;
        _analyzedLen = upTo;
        aiWarning = parsed == null ? 'AI 回覆格式唔啱，下一輪再試。' : null;
      });
    } catch (e) {
      _set(() => aiWarning = '重點分析失敗：$e');
    } finally {
      _analyzing = false;
    }
  }

  Future<String> _summarize(String text) async {
    final ai = _ai;
    if (ai == null || text.trim().isEmpty) return '';
    if (text.length <= ai.maxInputChars) {
      return ai.complete(system: Prompts.summarySystem, user: text, quality: Quality.best);
    }
    // 本機模型讀唔晒：分段濃縮，再合埋總結。
    final notes = <String>[];
    for (var i = 0; i < text.length; i += ai.maxInputChars) {
      final end = (i + ai.maxInputChars).clamp(0, text.length);
      notes.add(await ai.complete(system: Prompts.partialSummarySystem, user: text.substring(i, end)));
      _set(() => status = '整理總結中（${notes.length}）…');
    }
    var combined = notes.join('\n');
    if (combined.length > ai.maxInputChars) combined = combined.substring(0, ai.maxInputChars);
    return ai.complete(system: Prompts.summarySystem, user: combined, quality: Quality.best);
  }

  Future<void> stop() async {
    if (state != LiveState.recording) return;
    _set(() {
      state = LiveState.finishing;
      status = '完成緊轉錄…';
    });
    _clock?.cancel();
    _segmentTimer?.cancel();
    _analysisTimer?.cancel();
    _watch.stop();
    await _recorder.stop();
    await _wav?.close();
    final engine = _engine;
    if (engine != null) {
      final finalText = await engine.stop();
      if (!_sentenceMode && finalText.isNotEmpty) transcript = finalText;
    }
    await _transcriptSub?.cancel();
    if (!_sentenceMode) _commitSegment();
    // 等埋最後幾句翻譯。
    for (var i = 0; i < 20 && segments.any((s) => s.translation == ''); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }

    if (_ai != null) {
      _set(() => status = '更新重點…');
      await _analyze(force: true);
      _set(() => status = '寫緊會後總結…');
      try {
        summary = (await _summarize(segments.map((s) => s.text).join('\n'))).trim();
      } catch (e) {
        aiWarning = '總結失敗：$e';
      }
    }

    final r = Recording(
      id: _id,
      hasAudio: _wav != null,
      title: '錄音 ${_fmtDate(_startedAt)}',
      createdAt: _startedAt,
      duration: _watch.elapsed,
      language: _settings?.language.label ?? '',
      engineLabel: [speechLabel, aiLabel].where((s) => s.isNotEmpty).join(' · '),
      segments: List.of(segments),
      keyPoints: keyPoints,
      summary: summary,
      costUsd: _sentenceMode ? UsageMeter.instance.total : null,
    );
    await _store.save(r);
    await _ai?.dispose();
    _set(() {
      saved = r;
      state = LiveState.done;
      status = '已儲存';
    });
  }

  static String _fmtDate(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  void dispose() {
    _clock?.cancel();
    _segmentTimer?.cancel();
    _analysisTimer?.cancel();
    _transcriptSub?.cancel();
    if (state == LiveState.recording) {
      _recorder.stop();
      _engine?.stop();
    }
    _recorder.dispose();
    _ai?.dispose();
    super.dispose();
  }
}
