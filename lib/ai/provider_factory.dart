import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/settings.dart';
import '../speech/cloud_speech_engine.dart';
import '../speech/speech_engine.dart';
import '../speech/whisper_engine.dart';
import 'cloud_providers.dart';
import 'local_provider.dart';
import 'text_provider.dart';

class SetupException implements Exception {
  SetupException(this.message);
  final String message;
  @override
  String toString() => message;
}

class ProviderFactory {
  /// 問本機 AI 有咩模型，揀第一個。連唔到就話用戶知。
  static Future<String> _firstLocalModel(String name, String base) async {
    try {
      final res = await http.get(Uri.parse('$base/v1/models')).timeout(const Duration(seconds: 3));
      final data = (jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>)['data'] as List? ?? [];
      if (data.isNotEmpty) return (data.first as Map)['id'] as String;
      throw SetupException('$name 入面未有模型。請先喺 $name 下載一個模型（例如 qwen2.5）。');
    } on SetupException {
      rethrow;
    } catch (_) {
      throw SetupException('連唔到你部機嘅 $name。請確認 $name 已經開咗（LM Studio 要開「Local Server」）。');
    }
  }

  static Future<String> _key(String name, String forWhat) async {
    final k = await ApiKeys.read(name);
    if (k == null || k.isEmpty) {
      throw SetupException('未設定 $forWhat 嘅 API key。請去「設定」加入，或者改用本機。');
    }
    return k;
  }

  static Future<SpeechEngine> speech(AppSettings s, {void Function(double)? onDownloadProgress}) async {
    switch (s.effectiveSpeechSource) {
      case SpeechSource.onDevice:
        return WhisperEngine(language: s.language, size: s.whisperSize, onDownloadProgress: onDownloadProgress);
      case SpeechSource.openAI:
        return CloudSpeechEngine(
          source: SpeechSource.openAI,
          apiKey: await _key('openai', 'ChatGPT（OpenAI）'),
          language: s.language,
          meetingLanguages: s.meetingLanguages.toList(),
          openAIModel: s.openAISpeechModel,
        );
      case SpeechSource.gemini:
        return CloudSpeechEngine(
          source: SpeechSource.gemini,
          apiKey: await _key('gemini', 'Gemini'),
          language: s.language,
          geminiModel: s.modelFor(TextProviderKind.gemini),
        );
    }
  }

  static Future<TextProvider> text(AppSettings s, {void Function(double)? onDownloadProgress}) async {
    final kind = s.effectiveTextProvider;
    if (kind == TextProviderKind.ollama || kind == TextProviderKind.lmStudio) {
      final name = kind == TextProviderKind.ollama ? 'Ollama' : 'LM Studio';
      final base = kind == TextProviderKind.ollama ? 'http://localhost:11434' : 'http://localhost:1234';
      var model = s.models[kind]?.trim() ?? '';
      if (model.isEmpty) model = await _firstLocalModel(name, base);
      return OpenAICompatibleProvider.localServer(name: name, baseUrl: base, model: model);
    }
    if (kind == TextProviderKind.local) {
      return LocalProvider(onDownloadProgress: onDownloadProgress);
    }
    final model = s.modelFor(kind);
    switch (kind) {
      case TextProviderKind.claude:
        return ClaudeProvider(apiKey: await _key('anthropic', 'Claude'), model: model);
      case TextProviderKind.openAI:
        return OpenAIResponsesProvider(apiKey: await _key('openai', 'ChatGPT（OpenAI）'), model: model);
      case TextProviderKind.gemini:
        return GeminiProvider(apiKey: await _key('gemini', 'Gemini'), model: model);
      case TextProviderKind.deepSeek:
        return OpenAICompatibleProvider.deepSeek(apiKey: await _key('deepseek', 'DeepSeek'), model: model);
      case TextProviderKind.openRouter:
        final key = await ApiKeys.read('openrouter');
        if (key == null || key.isEmpty) {
          throw SetupException('未登入 OpenRouter。請去「設定」撳「登入」。');
        }
        return OpenAICompatibleProvider.openRouter(apiKey: key, model: model);
      case TextProviderKind.local:
      case TextProviderKind.ollama:
      case TextProviderKind.lmStudio:
        return LocalProvider(onDownloadProgress: onDownloadProgress);
    }
  }
}
