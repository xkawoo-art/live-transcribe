import 'dart:convert';

class TranscriptSegment {
  TranscriptSegment({required this.start, required this.end, required this.text, this.translation, Map<String, String>? translations})
      : translations = translations ?? {};

  Duration start;
  Duration end;
  String text;

  /// 所有譯文合埋一段（匯出用）。'' 即係翻譯緊。
  String? translation;

  /// 每種語言嘅譯文：語言名 → 譯文。
  Map<String, String> translations;

  void setTranslations(Map<String, String> t) {
    translations = t;
    translation = t.length == 1 ? t.values.first : t.entries.map((e) => '${e.key}：${e.value}').join('\n');
  }

  Map<String, dynamic> toJson() => {
        'start': start.inMilliseconds,
        'end': end.inMilliseconds,
        'text': text,
        if (translation != null) 'translation': translation,
        if (translations.isNotEmpty) 'translations': translations,
      };

  factory TranscriptSegment.fromJson(Map<String, dynamic> j) => TranscriptSegment(
        start: Duration(milliseconds: j['start'] as int? ?? 0),
        end: Duration(milliseconds: j['end'] as int? ?? 0),
        text: j['text'] as String? ?? '',
        translation: j['translation'] as String?,
        translations: (j['translations'] as Map?)?.map((k, v) => MapEntry(k.toString(), v.toString())),
      );
}

class KeyPoints {
  KeyPoints({
    List<String>? points,
    List<String>? decisions,
    List<String>? actionItems,
    List<String>? questions,
  })  : points = points ?? [],
        decisions = decisions ?? [],
        actionItems = actionItems ?? [],
        questions = questions ?? [];

  final List<String> points;
  final List<String> decisions;
  final List<String> actionItems;
  final List<String> questions;

  bool get isEmpty => points.isEmpty && decisions.isEmpty && actionItems.isEmpty && questions.isEmpty;

  Map<String, dynamic> toJson() => {
        'points': points,
        'decisions': decisions,
        'actionItems': actionItems,
        'questions': questions,
      };

  static List<String> _list(dynamic v) =>
      v is List ? v.map((e) => e.toString()).where((s) => s.trim().isNotEmpty).toList() : <String>[];

  factory KeyPoints.fromJson(Map<String, dynamic> j) => KeyPoints(
        points: _list(j['points']),
        decisions: _list(j['decisions']),
        actionItems: _list(j['actionItems']),
        questions: _list(j['questions']),
      );

  /// 由 AI 回覆入面搵出 JSON。搵唔到就回傳 null。
  static KeyPoints? tryParse(String reply) {
    final start = reply.indexOf('{');
    final end = reply.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    try {
      final decoded = jsonDecode(reply.substring(start, end + 1));
      if (decoded is Map<String, dynamic>) return KeyPoints.fromJson(decoded);
    } catch (_) {}
    return null;
  }
}

class Recording {
  Recording({
    required this.id,
    required this.title,
    required this.createdAt,
    this.duration = Duration.zero,
    this.language = '',
    this.engineLabel = '',
    List<TranscriptSegment>? segments,
    KeyPoints? keyPoints,
    this.summary = '',
    this.costUsd,
    this.hasAudio = false,
  })  : segments = segments ?? [],
        keyPoints = keyPoints ?? KeyPoints();

  final String id;
  String title;
  final DateTime createdAt;
  Duration duration;
  String language;
  String engineLabel;
  List<TranscriptSegment> segments;
  KeyPoints keyPoints;
  String summary;

  /// 估算費用（美金）。
  double? costUsd;

  /// 有冇錄音檔（WAV）。
  bool hasAudio;

  String get fullText => segments.map((s) => s.text).join('\n');

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'createdAt': createdAt.toIso8601String(),
        'duration': duration.inMilliseconds,
        'language': language,
        'engineLabel': engineLabel,
        'segments': segments.map((s) => s.toJson()).toList(),
        'keyPoints': keyPoints.toJson(),
        'summary': summary,
        if (costUsd != null) 'costUsd': costUsd,
        'hasAudio': hasAudio,
      };

  factory Recording.fromJson(Map<String, dynamic> j) => Recording(
        id: j['id'] as String,
        title: j['title'] as String? ?? '',
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
        duration: Duration(milliseconds: j['duration'] as int? ?? 0),
        language: j['language'] as String? ?? '',
        engineLabel: j['engineLabel'] as String? ?? '',
        segments: (j['segments'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(TranscriptSegment.fromJson)
            .toList(),
        keyPoints: j['keyPoints'] is Map<String, dynamic>
            ? KeyPoints.fromJson(j['keyPoints'] as Map<String, dynamic>)
            : KeyPoints(),
        summary: j['summary'] as String? ?? '',
        costUsd: (j['costUsd'] as num?)?.toDouble(),
        hasAudio: j['hasAudio'] as bool? ?? false,
      );
}
