import '../core/models.dart';
import '../core/settings.dart';

class Prompts {
  static const String keyPointsSystem = '你係一個會議同課堂助手。你會收到「之前嘅重點」同「新增逐字稿」。'
      '請更新重點，合併重複嘅內容，刪走已經唔啱嘅。'
      '只輸出一個 JSON 物件，格式：'
      '{"points":["重點"],"decisions":["已決定嘅事"],"actionItems":["邊個要做咩"],"questions":["未解答嘅問題"]}。'
      '每項一句，最多 8 項。一律用繁體中文寫（人名、公司名、專有名詞可以保留原文）。'
      '注意分清楚：只有與會者明確同意咗嘅先放入 decisions；提議、條件、未確認嘅放入 points，並寫明「提議」或「條件」；'
      '未有答案嘅放入 questions。唔好將提議當成決定。唔好輸出 JSON 以外嘅文字。';

  static String keyPointsUser(KeyPoints previous, String newText) =>
      '之前嘅重點：\n${previous.isEmpty ? '（未有）' : _json(previous)}\n\n新增逐字稿：\n$newText';

  static const String summarySystem = '你係一個會議同課堂助手。請根據逐字稿寫一份完整紀錄，用 Markdown：'
      '先用兩三句總結，然後分「重點」、「決定」、「行動項目」、「未解答問題」四節，每節用點列。'
      '冇內容嘅節就寫「冇」。一律用繁體中文寫（即使逐字稿係英文或者韓文）。只有明確同意咗嘅先算「決定」。唔好作出逐字稿冇講過嘅內容。';

  static const String partialSummarySystem = '請將以下一段逐字稿濃縮成 5 至 10 個點，保留人名、數字、決定同行動項目。中文用繁體中文。';

  static String translateSystem(TranslationTarget target, {TranslationTarget? counterpart}) {
    final chineseTarget = target == TranslationTarget.traditionalChinese ||
        target == TranslationTarget.simplifiedChinese ||
        target == TranslationTarget.taiwanese;
    final swap = chineseTarget && counterpart != null && counterpart != TranslationTarget.none
        ? '如果原文本身已經係中文（包括廣東話），就翻譯成${counterpart.label}。'
        : '';
    return '你係會議即時翻譯員。將用戶提供嘅一句說話翻譯成${target.label}。$swap'
        '只輸出譯文，唔好解釋，唔好加引號。原文可能係口語或者唔完整，請按意思自然咁翻譯。';
  }

  /// 一次譯做幾種語言，回覆 JSON：{"語言名": "譯文"}。
  static String translateMultiSystem(List<TranslationTarget> targets) {
    final names = targets.map((t) => t.label).join('、');
    return '你係會議即時翻譯員。將用戶提供嘅一句說話翻譯成以下每種語言：$names。'
        '如果原文本身已經係其中一種語言，嗰種就直接寫返原文（中文用繁體字）。'
        '只輸出一個 JSON 物件，key 係語言名稱（$names），value 係譯文。唔好輸出 JSON 以外嘅文字。'
        '原文可能係口語或者唔完整，請按意思自然咁翻譯。';
  }

  static String _json(KeyPoints k) {
    String list(List<String> l) => '[${l.map((s) => '"${s.replaceAll('"', '\\"')}"').join(',')}]';
    return '{"points":${list(k.points)},"decisions":${list(k.decisions)},'
        '"actionItems":${list(k.actionItems)},"questions":${list(k.questions)}}';
  }
}
