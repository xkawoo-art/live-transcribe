/// 分析同翻譯用嘅 AI。fast = 即時重點／翻譯；best = 會後總結。
enum Quality { fast, best }

abstract class TextProvider {
  String get label;

  /// 本機模型一次讀唔到太長，雲端模型可以。用嚟決定要唔要分段。
  int get maxInputChars;

  Future<String> complete({required String system, required String user, Quality quality = Quality.fast});

  Future<void> dispose() async {}
}

class AIException implements Exception {
  AIException(this.message);
  final String message;
  @override
  String toString() => message;
}
