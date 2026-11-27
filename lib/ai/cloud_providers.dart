import 'dart:convert';

import 'package:http/http.dart' as http;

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
