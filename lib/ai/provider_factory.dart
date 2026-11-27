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
  static Future<String> _key(String name, String forWhat) async {
    final k = await ApiKeys.read(name);
    if (k == null || k.isEmpty) {
      throw SetupException('未設定 $forWhat 嘅 API key。請去「設定」加入，或者改用本機。');
    }
    return k;
  }

  static Future<SpeechEngine> speech(AppSettings s) async {
    switch (s.effectiveSpeechSource) {
      case SpeechSource.onDevice:
        return WhisperEngine(language: s.language, size: s.whisperSize);
      case SpeechSource.openAI:
        return CloudSpeechEngine(
          source: SpeechSource.openAI,
          apiKey: await _key('openai', 'ChatGPT（OpenAI）'),
          language: s.language,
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
    if (kind == TextProviderKind.local) {
      return LocalProvider(onDownloadProgress: onDownloadProgress);
    }
    final model = s.modelFor(kind);
    switch (kind) {
      case TextProviderKind.claude:
        return ClaudeProvider(apiKey: await _key('anthropic', 'Claude'), model: model);
      case TextProviderKind.openAI:
        return OpenAICompatibleProvider.openAI(apiKey: await _key('openai', 'ChatGPT（OpenAI）'), model: model);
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
        return LocalProvider(onDownloadProgress: onDownloadProgress);
    }
  }
}
