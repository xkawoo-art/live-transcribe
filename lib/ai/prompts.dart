import '../core/models.dart';
import '../core/settings.dart';

class Prompts {
  static const String keyPointsSystem = '你係一個會議同課堂助手。你會收到「之前嘅重點」同「新增逐字稿」。'
      '請更新重點，合併重複嘅內容，刪走已經唔啱嘅。'
      '只輸出一個 JSON 物件，格式：'
      '{"points":["重點"],"decisions":["已決定嘅事"],"actionItems":["邊個要做咩"],"questions":["未解答嘅問題"]}。'
      '每項一句，最多 8 項。內容用同逐字稿相同嘅語言；中文一律用繁體中文。唔好輸出 JSON 以外嘅文字。';

  static String keyPointsUser(KeyPoints previous, String newText) =>
      '之前嘅重點：\n${previous.isEmpty ? '（未有）' : _json(previous)}\n\n新增逐字稿：\n$newText';

  static const String summarySystem = '你係一個會議同課堂助手。請根據逐字稿寫一份完整紀錄，用 Markdown：'
      '先用兩三句總結，然後分「重點」、「決定」、「行動項目」、「未解答問題」四節，每節用點列。'
      '冇內容嘅節就寫「冇」。中文一律用繁體中文。唔好作出逐字稿冇講過嘅內容。';

  static const String partialSummarySystem = '請將以下一段逐字稿濃縮成 5 至 10 個點，保留人名、數字、決定同行動項目。中文用繁體中文。';

  static String translateSystem(TranslationTarget target) =>
      '將用戶提供嘅文字翻譯成${target.label}。只輸出譯文，唔好解釋，唔好加引號。'
      '原文可能係廣東話口語，請按意思翻譯。';

  static String _json(KeyPoints k) {
    String list(List<String> l) => '[${l.map((s) => '"${s.replaceAll('"', '\\"')}"').join(',')}]';
    return '{"points":${list(k.points)},"decisions":${list(k.decisions)},'
        '"actionItems":${list(k.actionItems)},"questions":${list(k.questions)}}';
  }
}
