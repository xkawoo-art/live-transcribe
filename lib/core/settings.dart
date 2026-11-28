import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 錄音時講嘅語言。
enum SpeechLanguage {
  cantonese('廣東話', 'zh', '以下係廣東話對話嘅逐字稿，用繁體中文書寫，保留口語。'),
  mandarinTraditional('國語（繁體）', 'zh', '以下是國語對話的逐字稿，使用繁體中文。'),
  mandarinSimplified('普通话（简体）', 'zh', '以下是普通话对话的逐字稿，使用简体中文。'),
  taiwanese('台語', 'zh', '以下是台語對話的逐字稿，盡量用台文漢字書寫。'),
  english('英文', 'en', null),
  korean('韓文', 'ko', null),
  french('法文', 'fr', null),
  german('德文', 'de', null),
  spanish('西班牙文', 'es', null),
  vietnamese('越南文', 'vi', null),
  indonesian('印尼文', 'id', null),
  malay('馬來文', 'ms', null),
  auto('自動偵測', 'auto', null);

  const SpeechLanguage(this.label, this.whisperCode, this.prompt);
  final String label;
  final String whisperCode;
  final String? prompt;
}

/// 翻譯目標。
enum TranslationTarget {
  none('唔翻譯'),
  english('英文'),
  traditionalChinese('繁體中文'),
  simplifiedChinese('簡體中文'),
  japanese('日文'),
  korean('韓文'),
  french('法文'),
  german('德文'),
  spanish('西班牙文'),
  vietnamese('越南文'),
  indonesian('印尼文'),
  malay('馬來文'),
  taiwanese('台語（台文漢字）');

  const TranslationTarget(this.label);
  final String label;
}

/// 邊個負責「聽」（語音轉文字）。
enum SpeechSource {
  onDevice('本機 Whisper（離線）'),
  openAI('ChatGPT（OpenAI）'),
  gemini('Gemini（Google）');

  const SpeechSource(this.label);
  final String label;
}

/// 邊個負責分析同翻譯。
enum TextProviderKind {
  openRouter('登入 OpenRouter（一個帳戶用晒四個 AI）', 'openrouter', 'anthropic/claude-opus-5.5'),
  local('內置本機 AI（離線）', null, 'qwen2.5-3b'),
  ollama('你部機嘅 Ollama（離線）', null, ''),
  lmStudio('你部機嘅 LM Studio（離線）', null, ''),
  claude('Claude（Anthropic）', 'anthropic', 'claude-opus-5-5'),
  openAI('ChatGPT（OpenAI）', 'openai', 'gpt-4.1-mini'),
  gemini('Gemini（Google）', 'gemini', 'gemini-2.5-flash'),
  deepSeek('DeepSeek', 'deepseek', 'deepseek-chat');

  const TextProviderKind(this.label, this.keyName, this.defaultModel);
  final String label;
  final String? keyName;
  final String defaultModel;

  /// 喺部機度行、唔使帳戶嘅選項。
  bool get isLocal => this == local || this == ollama || this == lmStudio;

  static List<TextProviderKind> get localKinds => values.where((k) => k.isLocal).toList();
}

/// 登入 OpenRouter 之後可以揀用邊個 AI。模型名可能會變，設定入面可以改。
enum OpenRouterModel {
  claude('Claude', 'anthropic/claude-opus-5.5'),
  chatGPT('ChatGPT', 'openai/gpt-5-mini'),
  gemini('Gemini', 'google/gemini-2.5-flash'),
  deepSeek('DeepSeek', 'deepseek/deepseek-chat');

  const OpenRouterModel(this.label, this.slug);
  final String label;
  final String slug;
}

/// 本機 Whisper 模型大細。越大越準，但越慢、越食記憶體。
enum WhisperSize {
  base('base（快，約 150 MB）'),
  small('small（建議，約 500 MB）'),
  medium('medium（準，約 1.5 GB）');

  const WhisperSize(this.label);
  final String label;
}

class AppSettings {
  AppSettings({
    required this.language,
    required this.translationTarget,
    required this.speechSource,
    required this.textProvider,
    required this.whisperSize,
    required this.analysisSeconds,
    required this.models,
    required this.aiEnabled,
    required this.counterpart,
  });

  /// 對方講中文（廣東話）時，譯做咩語言（英文或者韓文）。
  TranslationTarget counterpart;

  /// 譯做邊幾種語言（可以揀多種，例如繁體中文同英文）。
  Set<TranslationTarget> translationTargets = {};

  /// 實際用嘅翻譯語言（未揀多種就用舊嘅單一設定）。
  List<TranslationTarget> get effectiveTargets {
    final t = translationTargets.where((x) => x != TranslationTarget.none).toList();
    if (t.isNotEmpty) return t;
    return translationTarget == TranslationTarget.none ? [] : [translationTarget];
  }

  /// 會議會出現嘅語言（自動偵測時只喺呢幾種入面認，會準啲）。
  Set<SpeechLanguage> meetingLanguages = {SpeechLanguage.cantonese, SpeechLanguage.english, SpeechLanguage.korean};

  /// ChatGPT 聽寫用嘅模型。
  String openAISpeechModel = 'gpt-4o-transcribe';

  /// 一鍵設定「會議模式」：ChatGPT 聽聲、即時翻譯做繁體中文、每 30 秒更新重點。
  void applyMeetingPreset() {
    aiEnabled = true;
    speechSource = SpeechSource.openAI;
    textProvider = TextProviderKind.openAI;
    language = SpeechLanguage.auto;
    translationTarget = TranslationTarget.traditionalChinese;
    if (translationTargets.isEmpty) translationTargets = {TranslationTarget.traditionalChinese};
    analysisSeconds = 30;
  }

  bool get isMeetingPreset =>
      aiEnabled && speechSource == SpeechSource.openAI && textProvider == TextProviderKind.openAI;

  SpeechLanguage language;
  TranslationTarget translationTarget;
  SpeechSource speechSource;
  TextProviderKind textProvider;
  WhisperSize whisperSize;
  int analysisSeconds;
  Map<TextProviderKind, String> models;

  /// 用唔用雲端 AI（AI Empower）。關咗就全部喺本機做，唔使任何帳戶。
  bool aiEnabled;

  String modelFor(TextProviderKind kind) {
    final v = models[kind]?.trim() ?? '';
    return v.isEmpty ? kind.defaultModel : v;
  }

  /// 未開 AI 模式就永遠用本機。
  SpeechSource get effectiveSpeechSource => aiEnabled ? speechSource : SpeechSource.onDevice;
  TextProviderKind get effectiveTextProvider =>
      aiEnabled || textProvider.isLocal ? textProvider : TextProviderKind.local;

  static T _enum<T extends Enum>(List<T> values, String? name, T fallback) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return fallback;
  }

  static Future<AppSettings> load() async {
    final p = await SharedPreferences.getInstance();
    final s = AppSettings(
      language: _enum(SpeechLanguage.values, p.getString('language'), SpeechLanguage.cantonese),
      translationTarget:
          _enum(TranslationTarget.values, p.getString('translationTarget'), TranslationTarget.none),
      speechSource: _enum(SpeechSource.values, p.getString('speechSource'), SpeechSource.onDevice),
      textProvider: _enum(TextProviderKind.values, p.getString('textProvider'), TextProviderKind.openRouter),
      aiEnabled: p.getBool('aiEnabled') ?? false,
      counterpart: _enum(TranslationTarget.values, p.getString('counterpart'), TranslationTarget.english),
      whisperSize: _enum(WhisperSize.values, p.getString('whisperSize'), WhisperSize.small),
      analysisSeconds: p.getInt('analysisSeconds') ?? 60,
      models: {
        for (final k in TextProviderKind.values) k: p.getString('model.${k.name}') ?? '',
      },
    );
    s.openAISpeechModel = p.getString('openAISpeechModel') ?? s.openAISpeechModel;
    final tt = p.getStringList('translationTargets');
    if (tt != null) {
      s.translationTargets = {
        for (final n in tt)
          for (final t in TranslationTarget.values)
            if (t.name == n && t != TranslationTarget.none) t,
      };
    }
    final ml = p.getStringList('meetingLanguages');
    if (ml != null) {
      s.meetingLanguages = {
        for (final n in ml)
          for (final l in SpeechLanguage.values)
            if (l.name == n && l != SpeechLanguage.auto) l,
      };
    }
    return s;
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('language', language.name);
    await p.setString('translationTarget', translationTarget.name);
    await p.setString('speechSource', speechSource.name);
    await p.setString('textProvider', textProvider.name);
    await p.setString('whisperSize', whisperSize.name);
    await p.setInt('analysisSeconds', analysisSeconds);
    await p.setBool('aiEnabled', aiEnabled);
    await p.setString('counterpart', counterpart.name);
    await p.setString('openAISpeechModel', openAISpeechModel);
    await p.setStringList('translationTargets', [for (final t in translationTargets) t.name]);
    await p.setStringList('meetingLanguages', [for (final l in meetingLanguages) l.name]);
    for (final e in models.entries) {
      await p.setString('model.${e.key.name}', e.value);
    }
  }
}

/// API key 存喺系統嘅安全儲存（Mac／iPhone：Keychain；Windows：Credential Locker；Android：加密儲存）。
class ApiKeys {
  ApiKeys._();

  static final FlutterSecureStorage _storage = Platform.isMacOS
      ? const FlutterSecureStorage(mOptions: MacOsOptions(usesDataProtectionKeychain: false))
      : const FlutterSecureStorage();

  static Future<String?> read(String name) => _storage.read(key: 'apikey.$name');

  static Future<void> write(String name, String value) async {
    if (value.trim().isEmpty) {
      await _storage.delete(key: 'apikey.$name');
    } else {
      await _storage.write(key: 'apikey.$name', value: value.trim());
    }
  }
}
