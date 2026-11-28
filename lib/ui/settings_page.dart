import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ai/cloud_providers.dart';
import '../ai/openrouter_login.dart';

import '../core/settings.dart';
import 'api_key_guide.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  AppSettings? _s;
  bool _openRouterSignedIn = false;
  bool _signingIn = false;
  bool _loadingModels = false;
  List<String> _textModels = [];
  List<String> _speechModels = [];
  final Map<String, TextEditingController> _keys = {
    'anthropic': TextEditingController(),
    'openai': TextEditingController(),
    'gemini': TextEditingController(),
    'deepseek': TextEditingController(),
  };
  final Map<TextProviderKind, TextEditingController> _models = {
    for (final k in TextProviderKind.values) k: TextEditingController(),
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await AppSettings.load();
    for (final e in _keys.entries) {
      e.value.text = await ApiKeys.read(e.key) ?? '';
    }
    for (final e in _models.entries) {
      e.value.text = s.models[e.key] ?? '';
    }
    _openRouterSignedIn = ((await ApiKeys.read('openrouter')) ?? '').isNotEmpty;
    if (mounted) setState(() => _s = s);
  }

  Future<void> _save() async {
    final s = _s;
    if (s == null) return;
    for (final e in _models.entries) {
      s.models[e.key] = e.value.text;
    }
    await s.save();
    for (final e in _keys.entries) {
      await ApiKeys.write(e.key, e.value.text);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已儲存')));
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    for (final c in [..._keys.values, ..._models.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _dropdown<T extends Enum>(String label, T value, List<T> values, String Function(T) text, void Function(T) onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: DropdownButtonFormField<T>(
        initialValue: value,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        items: [for (final v in values) DropdownMenuItem(value: v, child: Text(text(v)))],
        onChanged: (v) {
          if (v != null) setState(() => onChanged(v));
        },
      ),
    );
  }

  Widget _field(String label, TextEditingController c, {bool secret = false, String? hint}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: TextField(
          controller: c,
          obscureText: secret,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder()),
        ),
      );

  Widget _keyField(String label, String name, String getKeyUrl) => Row(
        children: [
          Expanded(child: _field(label, _keys[name]!, secret: true)),
          TextButton(
            onPressed: () => launchUrl(Uri.parse(getKeyUrl), mode: LaunchMode.externalApplication),
            child: const Text('攞 key'),
          ),
        ],
      );

  Future<void> _signInOpenRouter() async {
    setState(() => _signingIn = true);
    try {
      final key = await OpenRouterLogin.signIn();
      await ApiKeys.write('openrouter', key);
      if (mounted) setState(() => _openRouterSignedIn = true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  Future<void> _signOutOpenRouter() async {
    await ApiKeys.write('openrouter', '');
    if (mounted) setState(() => _openRouterSignedIn = false);
  }

  Widget _openRouterCard(AppSettings s) {
    final controller = _models[TextProviderKind.openRouter]!;
    final current = OpenRouterModel.values.where((m) => m.slug == (controller.text.isEmpty ? TextProviderKind.openRouter.defaultModel : controller.text));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_openRouterSignedIn ? '已登入 OpenRouter' : '未登入',
                style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            const Text('用你自己嘅 OpenRouter 帳戶登入，一個帳戶就用得 Claude、ChatGPT、Gemini、DeepSeek。'
                '費用喺你嘅 OpenRouter 餘額扣，可以喺 OpenRouter 設上限。'),
            const SizedBox(height: 8),
            Row(children: [
              if (!_openRouterSignedIn)
                FilledButton.icon(
                  onPressed: _signingIn ? null : _signInOpenRouter,
                  icon: const Icon(Icons.login),
                  label: Text(_signingIn ? '請喺瀏覽器完成登入…' : '登入 OpenRouter'),
                )
              else
                OutlinedButton(onPressed: _signOutOpenRouter, child: const Text('登出')),
            ]),
            const SizedBox(height: 8),
            DropdownButtonFormField<OpenRouterModel>(
              initialValue: current.isEmpty ? null : current.first,
              decoration: const InputDecoration(labelText: '用邊個 AI', border: OutlineInputBorder()),
              items: [for (final m in OpenRouterModel.values) DropdownMenuItem(value: m, child: Text(m.label))],
              onChanged: (m) {
                if (m != null) setState(() => controller.text = m.slug);
              },
            ),
            _field('模型名稱（進階，可以改）', controller, hint: TextProviderKind.openRouter.defaultModel),
          ],
        ),
      ),
    );
  }

  Future<void> _loadModels() async {
    final key = _keys['openai']!.text.trim();
    if (key.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('請先貼上 OpenAI API key')));
      return;
    }
    setState(() => _loadingModels = true);
    try {
      final r = await OpenAIResponsesProvider.listModels(key);
      if (mounted) {
        setState(() {
          _textModels = r.text;
          _speechModels = r.speech;
          // 而家揀緊嘅模型唔喺列表（打錯名或者用唔到），就轉返預設。
          final tm = _models[TextProviderKind.openAI]!;
          final cur = tm.text.isEmpty ? TextProviderKind.openAI.defaultModel : tm.text;
          if (r.text.isNotEmpty && !r.text.contains(cur)) {
            tm.text = r.text.contains(TextProviderKind.openAI.defaultModel)
                ? TextProviderKind.openAI.defaultModel
                : r.text.first;
          }
          final s = _s;
          if (s != null && r.speech.isNotEmpty && !r.speech.contains(s.openAISpeechModel)) {
            s.openAISpeechModel = r.speech.contains('gpt-4o-transcribe') ? 'gpt-4o-transcribe' : r.speech.first;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('搵到 ${r.text.length} 個模型。揀好記得撳「儲存」。')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _loadingModels = false);
    }
  }

  Widget _modelPicker(String label, String current, List<String> options, void Function(String) onChanged) {
    final items = {current, ...options}.toList();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: DropdownButtonFormField<String>(
        key: ValueKey('$label${items.length}'),
        initialValue: current,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        items: [for (final m in items) DropdownMenuItem(value: m, child: Text('$m　（${openAIModelHint(m)}）'))],
        onChanged: (v) {
          if (v != null) setState(() => onChanged(v));
        },
      ),
    );
  }

  Widget _meetingCard(AppSettings s) {
    final on = s.isMeetingPreset;
    final textModel = _models[TextProviderKind.openAI]!;
    return Card(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(on ? '會議模式：已開' : '會議模式（建議）', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            const Text('同外國人開會用：對方講英文或者韓文，一句講完一兩秒就出字，右邊即時出繁體中文翻譯，'
                '每 30 秒更新重點。用 ChatGPT（OpenAI）API，大約每個鐘 US\$0.5 至 1，只係錄緊先收錢。'),
            const SizedBox(height: 8),
            _keyField('OpenAI API key', 'openai', 'https://platform.openai.com/api-keys'),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => showApiKeyGuide(context),
                icon: const Icon(Icons.help_outline),
                label: const Text('未有 key？教你點開（一步一步）'),
              ),
            ),
            Row(children: [
              const Expanded(child: Text('模型（撳右邊掣攞返你個戶口用得嘅模型）')),
              TextButton.icon(
                onPressed: _loadingModels ? null : _loadModels,
                icon: const Icon(Icons.refresh),
                label: Text(_loadingModels ? '載入中…' : '載入模型列表'),
              ),
            ]),
            _modelPicker('翻譯同重點用嘅模型', textModel.text.isEmpty ? TextProviderKind.openAI.defaultModel : textModel.text,
                _textModels, (v) => textModel.text = v),
            _modelPicker('聽寫（語音轉文字）用嘅模型', s.openAISpeechModel, _speechModels, (v) => s.openAISpeechModel = v),
            const Text('提示：翻譯要快，揀名有「mini」或者「instant」嘅模型；想重點寫得好啲，揀大啲嘅模型，但會慢啲同貴啲。'),
            const SizedBox(height: 8),
            const Text('會議會出現嘅語言（揀少啲會認得準啲）'),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final l in SpeechLanguage.values.where((l) => l != SpeechLanguage.auto))
                FilterChip(
                  label: Text(l.label),
                  selected: s.meetingLanguages.contains(l),
                  onSelected: (v) => setState(() => v ? s.meetingLanguages.add(l) : s.meetingLanguages.remove(l)),
                ),
            ]),
            const SizedBox(height: 12),
            const Text('翻譯成（可以揀多種，每種一欄）'),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final t in TranslationTarget.values.where((t) => t != TranslationTarget.none))
                FilterChip(
                  label: Text(t.label),
                  selected: s.effectiveTargets.contains(t),
                  onSelected: (v) => setState(() {
                    s.translationTargets = {...s.effectiveTargets};
                    v ? s.translationTargets.add(t) : s.translationTargets.remove(t);
                    if (s.translationTargets.isNotEmpty) s.translationTarget = s.translationTargets.first;
                  }),
                ),
            ]),
            const SizedBox(height: 8),
            if (s.effectiveTargets.length == 1)
            _dropdown('你講中文時譯做', s.counterpart, const [
              TranslationTarget.english, TranslationTarget.korean, TranslationTarget.japanese,
              TranslationTarget.french, TranslationTarget.german, TranslationTarget.spanish,
              TranslationTarget.vietnamese, TranslationTarget.indonesian, TranslationTarget.malay,
            ],
                (v) => v.label, (v) => s.counterpart = v),
            const SizedBox(height: 4),
            Row(children: [
              FilledButton.icon(
                onPressed: () => setState(s.applyMeetingPreset),
                icon: Icon(on ? Icons.check : Icons.bolt),
                label: Text(on ? '已設定好' : '一鍵設定會議模式'),
              ),
            ]),
            const SizedBox(height: 8),
            const Text('提示：網上會議（Zoom／Teams）請用喇叭播聲，唔好戴耳筒，等電腦咪聽到對方。'
                '設定好記得撳右上角「儲存」。可以喺 OpenAI 網站設每月上限。'),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final cloud = s?.aiEnabled ?? false;
    return Scaffold(
      appBar: AppBar(
        title: const Text('設定'),
        actions: [TextButton(onPressed: _save, child: const Text('儲存'))],
      ),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _meetingCard(s),
                const SizedBox(height: 16),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('其他模式（進階）'),
                  subtitle: const Text('本機離線、其他 AI 等，一般唔使改。'),
                  children: [
                Card(
                  child: SwitchListTile(
                    title: const Text('AI 模式（AI Empower）'),
                    subtitle: Text(cloud
                        ? '開咗：可以用 Claude、ChatGPT、Gemini、DeepSeek，需要你自己嘅 API key。'
                        : '關咗：全部喺部機做，唔使上網，唔使任何帳戶。'),
                    value: cloud,
                    onChanged: (v) => setState(() => s.aiEnabled = v),
                  ),
                ),
                const SizedBox(height: 16),
                Text('錄音', style: Theme.of(context).textTheme.titleMedium),
                _dropdown('講嘢語言', s.language, SpeechLanguage.values, (v) => v.label, (v) => s.language = v),
                _dropdown('翻譯成', s.translationTarget, TranslationTarget.values, (v) => v.label,
                    (v) => s.translationTarget = v),
                if (cloud)
                  _dropdown('邊個負責聽（語音轉文字）', s.speechSource, SpeechSource.values, (v) => v.label,
                      (v) => s.speechSource = v),
                if (!cloud || s.speechSource == SpeechSource.onDevice)
                  _dropdown('本機語音模型', s.whisperSize, WhisperSize.values, (v) => v.label, (v) => s.whisperSize = v),
                _dropdown('幾耐更新一次重點', _Interval.of(s.analysisSeconds), _Interval.values, (v) => v.label,
                    (v) => s.analysisSeconds = v.seconds),
                const SizedBox(height: 16),
                Text('分析同翻譯', style: Theme.of(context).textTheme.titleMedium),
                if (!cloud) ...[
                  _dropdown('用你部機邊個 AI', s.textProvider.isLocal ? s.textProvider : TextProviderKind.local,
                      TextProviderKind.localKinds, (v) => v.label, (v) => s.textProvider = v),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(switch (s.textProvider) {
                      TextProviderKind.ollama => '用你部機已經裝咗嘅 Ollama。App 會自動用第一個模型，或者喺下面填模型名。唔使帳戶，唔使上網。',
                      TextProviderKind.lmStudio => '用你部機已經裝咗嘅 LM Studio（要開「Local Server」）。唔使帳戶，唔使上網。',
                      _ => '用 App 內置嘅本機 AI（Qwen2.5 3B）。第一次用會下載約 2 GB，之後唔使上網。',
                    }),
                  ),
                  if (s.textProvider == TextProviderKind.ollama || s.textProvider == TextProviderKind.lmStudio)
                    _field('模型名稱（留空自動揀）', _models[s.textProvider]!),
                ],
                if (cloud) ...[
                  _dropdown('邊個 AI 負責分析同翻譯', s.textProvider, TextProviderKind.values, (v) => v.label,
                      (v) => s.textProvider = v),
                  if (s.textProvider == TextProviderKind.openRouter) _openRouterCard(s),
                  if (!s.textProvider.isLocal && s.textProvider != TextProviderKind.openRouter)
                    _field('模型名稱（留空用預設）', _models[s.textProvider]!, hint: s.textProvider.defaultModel),
                  if (s.textProvider == TextProviderKind.ollama || s.textProvider == TextProviderKind.lmStudio)
                    _field('模型名稱（留空自動揀）', _models[s.textProvider]!),
                  const SizedBox(height: 8),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('進階：直接用各家嘅 API key'),
                    subtitle: const Text('唔想用 OpenRouter，或者要用 ChatGPT／Gemini 聽聲，就喺度填。'),
                    children: [
                      _keyField('Claude（Anthropic）', 'anthropic', 'https://console.anthropic.com/settings/keys'),
                      _keyField('Gemini（Google，有免費額度）', 'gemini', 'https://aistudio.google.com/apikey'),
                      _keyField('DeepSeek', 'deepseek', 'https://platform.deepseek.com/api_keys'),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('用雲端 AI 時，文字（揀雲端語音就連聲音）會傳去嗰間公司。費用由你自己嘅帳戶付。'
                        'DeepSeek 嘅伺服器喺中國，敏感內容請小心。'),
                  ),
                ],
                  ],
                ),
              ],
            ),
    );
  }
}

enum _Interval {
  s30('每 30 秒', 30),
  s60('每 1 分鐘', 60),
  s120('每 2 分鐘', 120),
  s300('每 5 分鐘', 300);

  const _Interval(this.label, this.seconds);
  final String label;
  final int seconds;

  static _Interval of(int seconds) =>
      values.firstWhere((v) => v.seconds == seconds, orElse: () => _Interval.s60);
}
