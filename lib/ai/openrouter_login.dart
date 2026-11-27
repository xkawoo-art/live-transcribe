import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

/// 「用 OpenRouter 登入」：用戶喺瀏覽器登入自己嘅 OpenRouter 帳戶，
/// App 收到一條屬於用戶自己嘅 key（費用由用戶自己嘅 OpenRouter 餘額付）。
/// 一個帳戶就用得 Claude、ChatGPT、Gemini、DeepSeek。
/// 做法：OAuth PKCE，callback 用本機 localhost（OpenRouter 容許任何 port）。
/// 參考：https://openrouter.ai/docs/guides/overview/auth/oauth
class OpenRouterLogin {
  static String _randomVerifier() {
    final r = Random.secure();
    final bytes = List<int>.generate(48, (_) => r.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  static String _challenge(String verifier) =>
      base64UrlEncode(sha256.convert(utf8.encode(verifier)).bytes).replaceAll('=', '');

  /// 開瀏覽器俾用戶登入，成功就回傳 key。用戶 5 分鐘內冇完成就當取消。
  static Future<String> signIn() async {
    final verifier = _randomVerifier();
    final challenge = _challenge(verifier);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final callback = 'http://localhost:${server.port}/callback';
    try {
      final auth = Uri.https('openrouter.ai', '/auth', {
        'callback_url': callback,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'key_label': '即時逐字稿',
      });
      if (!await launchUrl(auth, mode: LaunchMode.externalApplication)) {
        throw Exception('開唔到瀏覽器。');
      }

      String? code;
      await for (final req in server.timeout(const Duration(minutes: 5))) {
        if (req.uri.path != '/callback') {
          req.response.statusCode = 404;
          await req.response.close();
          continue;
        }
        code = req.uri.queryParameters['code'];
        req.response.headers.contentType = ContentType.html;
        req.response.write('<html><body style="font-family:sans-serif;padding:40px">'
            '<h2>${code == null ? '登入唔成功' : '登入成功'}</h2><p>可以返去「即時逐字稿」App。</p></body></html>');
        await req.response.close();
        break;
      }
      if (code == null) throw Exception('登入取消咗。');

      final res = await http.post(
        Uri.parse('https://openrouter.ai/api/v1/auth/keys'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({'code': code, 'code_verifier': verifier, 'code_challenge_method': 'S256'}),
      );
      if (res.statusCode != 200) {
        throw Exception('OpenRouter 登入錯誤 ${res.statusCode}: ${utf8.decode(res.bodyBytes)}');
      }
      final key = (jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>)['key'] as String?;
      if (key == null || key.isEmpty) throw Exception('OpenRouter 冇俾 key。');
      return key;
    } on TimeoutException {
      throw Exception('登入超時，請再試。');
    } finally {
      await server.close(force: true);
    }
  }
}
