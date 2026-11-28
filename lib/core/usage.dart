/// 估算今次錄音用咗幾多錢（美金）。價錢係大約數，以 OpenAI 帳單為準。
class UsageMeter {
  UsageMeter._();
  static final UsageMeter instance = UsageMeter._();

  double audioSeconds = 0;
  String speechModel = '';
  final Map<String, ({int input, int output})> _tokens = {};

  void reset() {
    audioSeconds = 0;
    speechModel = '';
    _tokens.clear();
  }

  void addAudio(double seconds, String model) {
    audioSeconds += seconds;
    speechModel = model;
  }

  void addTokens(String model, int input, int output) {
    final t = _tokens[model] ?? (input: 0, output: 0);
    _tokens[model] = (input: t.input + input, output: t.output + output);
  }

  /// 每分鐘聽寫價錢。
  static double _speechPerMinute(String m) => m.contains('mini') ? 0.003 : 0.006;

  /// 每一百萬 token 價錢（輸入, 輸出）。唔識嘅模型用偏高嘅估計。
  static (double, double) _textPrice(String m) {
    const table = <String, (double, double)>{
      'gpt-4.1-nano': (0.10, 0.40),
      'gpt-4.1-mini': (0.40, 1.60),
      'gpt-4.1': (2.00, 8.00),
      'gpt-4o-mini': (0.15, 0.60),
      'gpt-4o': (2.50, 10.00),
      'gpt-5-nano': (0.05, 0.40),
      'gpt-5-mini': (0.25, 2.00),
      'gpt-5': (1.25, 10.00),
    };
    // 最長嘅名優先，例如 gpt-4.1-mini-2025… 對到 gpt-4.1-mini。
    final keys = table.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
    for (final k in keys) {
      if (m.startsWith(k)) return table[k]!;
    }
    return (2.00, 10.00);
  }

  double get speechCost => audioSeconds / 60 * _speechPerMinute(speechModel);

  double get textCost {
    var c = 0.0;
    for (final e in _tokens.entries) {
      final (i, o) = _textPrice(e.key);
      c += e.value.input / 1e6 * i + e.value.output / 1e6 * o;
    }
    return c;
  }

  double get total => speechCost + textCost;

  String get label => 'US\$${total.toStringAsFixed(total < 0.1 ? 3 : 2)}';
}
