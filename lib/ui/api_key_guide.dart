import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 一步一步教人開 OpenAI API key 同設上限。
Future<void> showApiKeyGuide(BuildContext context) {
  Widget step(String n, String text, {String? url, String? button}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(radius: 12, child: Text(n, style: const TextStyle(fontSize: 12))),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(text),
              if (url != null)
                TextButton.icon(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: Text(button ?? '打開網頁'),
                ),
            ]),
          ),
        ]),
      );

  return showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('點樣攞 OpenAI API key'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('API 同 ChatGPT Plus／Pro 月費係分開計，要另外開。大約 5 分鐘搞掂，按用量收費（每開一個鐘會大約 US\$0.5 至 1）。'),
            ),
            step('1', '開 OpenAI 開發者網站，用你嘅 ChatGPT 帳戶（或者 Google）登入。',
                url: 'https://platform.openai.com/', button: '打開 platform.openai.com'),
            step('2', '增值：撳「Add to credit balance」，輸入金額（建議先 US\$10），用信用卡付款。\n'
                '「Auto recharge（自動增值）」保持關閉，咁用完就會停，唔會扣多。',
                url: 'https://platform.openai.com/settings/organization/billing/overview', button: '打開增值頁'),
            step('3', '（建議）設每月上限同 email 提醒：喺「Limits」頁設每月預算，例如 US\$10，用到 8 蚊就通知你。',
                url: 'https://platform.openai.com/settings/organization/limits', button: '打開上限頁'),
            step('4', '開 key：撳「Create new secret key」，改個名（例如「會議 App」），撳建立。',
                url: 'https://platform.openai.com/api-keys', button: '打開 API keys 頁'),
            step('5', '條 key 只會顯示一次！即刻撳旁邊嘅「Copy」複製（好長，以「sk-」開頭）。'
                '之後頁面見到嘅「sk-...xxxx」係縮寫，複製嗰個用唔到。'),
            step('6', '返嚟呢度，喺「OpenAI API key」格貼上，撳「一鍵設定會議模式」，再撳右上角「儲存」。'),
            const Divider(),
            const Text('安全提示：條 key 好似密碼，唔好貼喺群組或者俾人。key 只會存喺你部電腦。'
                '唔想用就去 API keys 頁刪除，即刻失效。'),
          ]),
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('明白'))],
    ),
  );
}
