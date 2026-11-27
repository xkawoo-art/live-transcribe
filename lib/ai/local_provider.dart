import 'package:llamadart/llamadart.dart';

import 'text_provider.dart';

/// 本機開源模型（llama.cpp），完全離線。第一次用會下載模型（約 2 GB）。
/// 預設用 Qwen2.5 3B Instruct，中文表現較好。
class LocalProvider extends TextProvider {
  LocalProvider({this.modelUri = defaultModelUri, this.onDownloadProgress});

  static const String defaultModelUri =
      'hf://Qwen/Qwen2.5-3B-Instruct-GGUF/qwen2.5-3b-instruct-q4_k_m.gguf';

  final String modelUri;
  final void Function(double progress)? onDownloadProgress;

  LlamaEngine? _engine;
  Future<LlamaEngine>? _loading;

  @override
  String get label => '本機模型（Qwen2.5 3B）';

  /// 本機模型 context 有限，一次大約餵 3000 字。
  @override
  int get maxInputChars => 3000;

  Future<LlamaEngine> _ensure() {
    final ready = _engine;
    if (ready != null) return Future.value(ready);
    return _loading ??= LlamaEngine.load(
      LlamaModel(ModelSource.parse(modelUri)),
      params: const ModelParams(contextSize: 8192),
      onProgress: onDownloadProgress == null
          ? null
          : (p) {
              final total = p.totalBytes;
              if (total != null && total > 0) onDownloadProgress!(p.receivedBytes / total);
            },
    ).then((e) => _engine = e);
  }

  @override
  Future<String> complete({required String system, required String user, Quality quality = Quality.fast}) async {
    final engine = await _ensure();
    return engine
        .create(
          [
            LlamaChatMessage.fromText(role: LlamaChatRole.system, text: system),
            LlamaChatMessage.fromText(role: LlamaChatRole.user, text: user),
          ],
          params: GenerationParams(maxTokens: quality == Quality.fast ? 600 : 1200),
        )
        .text();
  }

  @override
  Future<void> dispose() async {
    final e = _engine;
    _engine = null;
    _loading = null;
    if (e != null) await e.dispose();
  }
}
