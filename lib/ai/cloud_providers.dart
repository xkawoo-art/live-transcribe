import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/usage.dart';
import 'text_provider.dart';

String _body(http.Response r) => utf8.decode(r.bodyBytes);

/// Claude（Anthropic Messages API，直接 HTTP）。
class ClaudeProvider extends TextProvider {
  ClaudeProvider({required this.apiKey, required this.model});
  final String apiKey;
  final String model;

  @override
  String get label => 'Claude（$model）';

  @override
  int get maxInputChars => 400000;

  @override
  Future<String> complete({required String system, required String user, Quality quality = Quality.fast}) async {
    final res = await http.post(
      Uri.parse('https://api.anthropic.com/v1/messages'),
      headers: {
        'x-api-key': apiKey,
        'anthropic-version': '2026-10-21',
        'anthropic-beta': 'server-side-fallback-2026-07-01',
        'content-type': 'application/json',
      },
      body: jsonEncode({
        'model': model,
        'max_tokens': 16000,
        'system': system,
        'messages': [
          {'role': 'user', 'content': user},
        ],
        // 即時重點用 low，會後總結用 medium。
        'output_config': {'effort': quality == Quality.fast ? 'low' : 'medium'},
        // 如果模型拒絕，伺服器會自動轉用後備模型。
        'fallbacks': 'default',
      }),
    );
    if (res.statusCode != 200) {
      throw AIException('Claude 錯誤 ${res.statusCode}: ${_body(res)}');
    }
    final j = jsonDecode(_body(res)) as Map<String, dynamic>;
    if (j['stop_reason'] == 'refusal') {
      throw AIException('Claude 拒絕咗呢個請求。');
    }
    final content = j['content'] as List? ?? [];
    return content
        .whereType<Map<String, dynamic>>()
        .where((b) => b['type'] == 'text')
        .map((b) => b['text'] as String? ?? '')
        .join();
  }
}

/// ChatGPT（OpenAI）同 DeepSeek 都用 OpenAI 格式嘅 chat completions。
class OpenAICompatibleProvider extends TextProvider {
  OpenAICompatibleProvider({
    required this.name,
    required this.endpoint,
    required this.apiKey,
    required this.model,
    this.maxChars = 100000,
  });

  final int maxChars;

  factory OpenAICompatibleProvider.openAI({required String apiKey, required String model}) =>
      OpenAICompatibleProvider(
        name: 'ChatGPT',
        endpoint: 'https://api.openai.com/v1/chat/completions',
        apiKey: apiKey,
        model: model,
      );

  factory OpenAICompatibleProvider.deepSeek({required String apiKey, required String model}) =>
      OpenAICompatibleProvider(
        name: 'DeepSeek',
        endpoint: 'https://api.deepseek.com/chat/completions',
        apiKey: apiKey,
        model: model,
      );

  factory OpenAICompatibleProvider.openRouter({required String apiKey, required String model}) =>
      OpenAICompatibleProvider(
        name: 'OpenRouter',
        endpoint: 'https://openrouter.ai/api/v1/chat/completions',
        apiKey: apiKey,
        model: model,
      );

  /// 用戶部機已經裝咗嘅本機 AI（OpenAI 格式 API，唔使 key）。
  factory OpenAICompatibleProvider.localServer({required String name, required String baseUrl, required String model}) =>
      OpenAICompatibleProvider(name: name, endpoint: '$baseUrl/v1/chat/completions', apiKey: 'local', model: model, maxChars: 6000);

  final String name;
  final String endpoint;
  final String apiKey;
  final String model;

  @override
  String get label => '$name（$model）';

  @override
  int get maxInputChars => maxChars;

  @override
  Future<String> complete({required String system, required String user, Quality quality = Quality.fast}) async {
    final res = await http.post(
      Uri.parse(endpoint),
      headers: {'Authorization': 'Bearer $apiKey', 'content-type': 'application/json'},
      body: jsonEncode({
        'model': model,
        'messages': [
          {'role': 'system', 'content': system},
          {'role': 'user', 'content': user},
        ],
      }),
    );
    if (res.statusCode != 200) {
      throw AIException('$name 錯誤 ${res.statusCode}: ${_body(res)}');
    }
    final j = jsonDecode(_body(res)) as Map<String, dynamic>;
    final choices = j['choices'] as List? ?? [];
    if (choices.isEmpty) return '';
    return ((choices.first as Map)['message'] as Map?)?['content'] as String? ?? '';
  }
}

/// ChatGPT（OpenAI）用 Responses API：新舊模型都用得（有啲新模型唔支援 chat completions）。
class OpenAIResponsesProvider extends TextProvider {
  OpenAIResponsesProvider({required this.apiKey, required this.model});
  final String apiKey;
  String model;

  /// 揀咗嘅模型用唔到時自動轉用呢個。
  static const String fallbackModel = 'gpt-4.1-mini';

  /// 自動轉咗模型時嘅提示（畫面會顯示）。
  String? notice;

  @override
  String get label => 'ChatGPT（$model）';

  @override
  int get maxInputChars => 100000;

  @override
  Future<String> complete({required String system, required String user, Quality quality = Quality.fast}) async {
    final res = await http.post(
      Uri.parse('https://api.openai.com/v1/responses'),
      headers: {'Authorization': 'Bearer $apiKey', 'content-type': 'application/json'},
      body: jsonEncode({'model': model, 'instructions': system, 'input': user, 'store': false}),
    );
    final body = _body(res);
    final badModel = (res.statusCode == 404 || res.statusCode == 400) &&
        (body.contains('model_not_found') || body.contains('does not exist') || body.contains('not supported'));
    if (badModel && model != fallbackModel) {
      notice = '模型「$model」用唔到，已自動轉用 $fallbackModel。請去設定揀過另一個。';
      model = fallbackModel;
      return complete(system: system, user: user, quality: quality);
    }
    if (res.statusCode != 200) {
      throw AIException('ChatGPT 錯誤 ${res.statusCode}: ${openAIErrorMessage(body)}');
    }
    final j = jsonDecode(body) as Map<String, dynamic>;
    final usage = j['usage'];
    if (usage is Map) {
      UsageMeter.instance.addTokens(
          model, (usage['input_tokens'] as num?)?.toInt() ?? 0, (usage['output_tokens'] as num?)?.toInt() ?? 0);
    }
    final out = StringBuffer();
    for (final item in (j['output'] as List? ?? []).whereType<Map<String, dynamic>>()) {
      if (item['type'] != 'message') continue;
      for (final c in (item['content'] as List? ?? []).whereType<Map<String, dynamic>>()) {
        if (c['type'] == 'output_text') out.write(c['text'] ?? '');
      }
    }
    return out.toString();
  }

  /// 攞返呢條 key 用得嘅模型：分析／翻譯用嘅同埋聽寫用嘅。
  static Future<({List<String> text, List<String> speech})> listModels(String apiKey) async {
    final res = await http.get(Uri.parse('https://api.openai.com/v1/models'),
        headers: {'Authorization': 'Bearer $apiKey'});
    if (res.statusCode != 200) {
      throw AIException('攞唔到模型列表（${res.statusCode}）：${openAIErrorMessage(_body(res))}');
    }
    final ids = ((jsonDecode(_body(res)) as Map<String, dynamic>)['data'] as List? ?? [])
        .map((m) => (m as Map)['id'] as String)
        .toList()
      ..sort((a, b) => b.compareTo(a));
    const notText = ['audio', 'realtime', 'transcribe', 'tts', 'image', 'embedding', 'search', 'moderation',
        'dall', 'whisper', 'codex', 'computer', 'sora', 'deep-research'];
    // 收埋有日期嘅舊版本（例如 gpt-4.1-mini-2025-04-14），只留主要名。
    final dated = RegExp(r'-\d{4}-\d{2}-\d{2}$|-\d{4}$|preview');
    final text = ids
        .where((id) => (id.startsWith('gpt') || RegExp(r'^o\d').hasMatch(id)) && !notText.any(id.contains))
        .where((id) => !dated.hasMatch(id))
        .toList();
    // 只留可以逐段上傳嘅聽寫模型（即時連線專用、分辨講者嘅格式唔同，收埋）。
    final speech = ids
        .where((id) => (id.contains('transcribe') || id == 'whisper-1') && !dated.hasMatch(id))
        .where((id) => !id.contains('live') && !id.contains('realtime') && !id.contains('diarize'))
        .toList();
    return (text: text, speech: speech);
  }
}

/// 模型名旁邊嘅簡單說明，等人易啲揀。
String openAIModelHint(String id) {
  if (id.contains('transcribe') || id == 'whisper-1') {
    if (id.contains('diarize')) return '分辨講者';
    return id.contains('mini') ? '平啲、快啲' : '準啲（建議）';
  }
  if (id.contains('chat-latest')) return '同 ChatGPT「Instant」差唔多';
  if (id.contains('nano')) return '最快最平，質素一般';
  if (id.contains('mini')) return '快、平（建議翻譯用）';
  if (id.contains('pro')) return '最強但好貴好慢，唔建議';
  return '強啲，慢啲貴啲';
}

/// 由 OpenAI 錯誤回覆抽出人睇得明嘅訊息。
String openAIErrorMessage(String body) {
  try {
    final e = (jsonDecode(body) as Map<String, dynamic>)['error'];
    if (e is Map && e['message'] is String) {
      final msg = e['message'] as String;
      if (e['code'] == 'invalid_api_key') return 'API key 唔啱，請重新複製完整嘅 key。';
      if (e['code'] == 'insufficient_quota') return 'OpenAI 戶口冇餘額，請去 OpenAI 網站增值。';
      if (e['code'] == 'model_not_found') return '揀咗嘅模型用唔到：$msg';
      return msg;
    }
  } catch (_) {}
  return body;
}

/// Gemini（Google）。
class GeminiProvider extends TextProvider {
  GeminiProvider({required this.apiKey, required this.model});
  final String apiKey;
  final String model;

  @override
  String get label => 'Gemini（$model）';

  @override
  int get maxInputChars => 400000;

  @override
  Future<String> complete({required String system, required String user, Quality quality = Quality.fast}) async {
    final res = await http.post(
      Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent'),
      headers: {'x-goog-api-key': apiKey, 'content-type': 'application/json'},
      body: jsonEncode({
        'systemInstruction': {
          'parts': [
            {'text': system},
          ],
        },
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': user},
            ],
          },
        ],
      }),
    );
    if (res.statusCode != 200) {
      throw AIException('Gemini 錯誤 ${res.statusCode}: ${_body(res)}');
    }
    final j = jsonDecode(_body(res)) as Map<String, dynamic>;
    final candidates = j['candidates'] as List? ?? [];
    if (candidates.isEmpty) return '';
    final parts = ((candidates.first as Map)['content'] as Map?)?['parts'] as List? ?? [];
    return parts.map((p) => (p as Map)['text'] ?? '').join();
  }
}
