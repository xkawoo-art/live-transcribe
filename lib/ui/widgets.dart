import 'package:material_ui/material_ui.dart';

import '../core/models.dart';

String fmtDuration(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

/// 細細個嘅標題，用喺面板頂。
class PanelHeader extends StatelessWidget {
  const PanelHeader({super.key, required this.icon, required this.title, this.trailing});
  final IconData icon;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 8),
      child: Row(children: [
        Icon(icon, size: 18, color: scheme.primary),
        const SizedBox(width: 8),
        Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const Spacer(),
        ?trailing,
      ]),
    );
  }
}

/// 冇內容時嘅提示。
class EmptyHint extends StatelessWidget {
  const EmptyHint({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 40, color: scheme.outline),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
        ]),
      ),
    );
  }
}

/// 重點面板：重點、決定、行動項目、未解答問題，每類一張卡。
class KeyPointsView extends StatelessWidget {
  const KeyPointsView({super.key, required this.keyPoints, this.emptyText = '講多一陣就會出重點。'});

  final KeyPoints keyPoints;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    if (keyPoints.isEmpty) return EmptyHint(icon: Icons.auto_awesome_outlined, text: emptyText);
    final scheme = Theme.of(context).colorScheme;

    Widget section(String title, IconData icon, Color color, List<String> items) {
      if (items.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
                  child: Icon(icon, size: 16, color: color),
                ),
                const SizedBox(width: 10),
                Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(width: 6),
                Text('${items.length}', style: TextStyle(color: scheme.onSurfaceVariant)),
              ]),
              const SizedBox(height: 10),
              for (final i in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      margin: const EdgeInsets.only(top: 8, right: 10),
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                    ),
                    Expanded(child: SelectableText(i, style: const TextStyle(height: 1.45))),
                  ]),
                ),
            ]),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      children: [
        section('重點', Icons.lightbulb_outline, scheme.primary, keyPoints.points),
        section('決定', Icons.check_circle_outline, Colors.green.shade600, keyPoints.decisions),
        section('行動項目', Icons.assignment_turned_in_outlined, Colors.orange.shade700, keyPoints.actionItems),
        section('未解答問題', Icons.help_outline, Colors.purple.shade400, keyPoints.questions),
      ],
    );
  }
}

/// 逐字稿：夠闊就「原文｜譯文一｜譯文二」分欄，窄就上下排。
class SegmentList extends StatelessWidget {
  const SegmentList({super.key, required this.segments, this.liveTail = '', this.controller});

  final List<TranscriptSegment> segments;
  final String liveTail;
  final ScrollController? controller;

  /// 所有出現過嘅譯文語言（保持次序）。
  List<String> get _languages {
    final out = <String>[];
    for (final s in segments) {
      for (final k in s.translations.keys) {
        if (!out.contains(k)) out.add(k);
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final langs = _languages;
    final legacy = langs.isEmpty && segments.any((s) => s.translation != null && s.translation!.isNotEmpty);
    final columns = legacy ? ['翻譯'] : langs;
    final hasPending = segments.any((s) => s.translation == '');
    const textStyle = TextStyle(fontSize: 16, height: 1.5);

    String? textFor(TranscriptSegment s, String lang) => legacy ? s.translation : s.translations[lang];

    Widget translationCell(TranscriptSegment s, String lang, {bool showLabel = false}) {
      final t = textFor(s, lang);
      if (s.translation == '') {
        return Text('翻譯中…', style: TextStyle(color: scheme.outline, fontStyle: FontStyle.italic));
      }
      if (t == null || t.isEmpty) return const SizedBox.shrink();
      // 譯文同原文一樣（即係原文已經係呢種語言），唔使再出多次。
      if (t.trim() == s.text.trim()) {
        return showLabel ? const SizedBox.shrink() : Text('（同原文）', style: TextStyle(color: scheme.outline, fontSize: 13));
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (showLabel)
          Text(lang, style: TextStyle(fontSize: 11, color: scheme.primary, fontWeight: FontWeight.w600)),
        SelectableText(t, style: textStyle.copyWith(color: scheme.onSurface.withValues(alpha: 0.85))),
      ]);
    }

    if (segments.isEmpty && liveTail.isEmpty) {
      return const EmptyHint(icon: Icons.graphic_eq, text: '開始講嘢，逐字稿同翻譯會喺度出現。');
    }

    return LayoutBuilder(builder: (context, box) {
      final side = (columns.isNotEmpty || hasPending) && box.maxWidth >= 80 + 230.0 * (1 + columns.length.clamp(1, 3));
      final header = side
          ? Padding(
              padding: const EdgeInsets.fromLTRB(76, 0, 16, 8),
              child: Row(children: [
                Expanded(child: _ColumnLabel('原文', color: scheme.onSurfaceVariant)),
                for (final l in columns) ...[
                  const SizedBox(width: 20),
                  Expanded(child: _ColumnLabel(l, color: scheme.primary)),
                ],
              ]),
            )
          : null;

      return ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 96),
        children: [
          ?header,
          for (final s in segments)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 60,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(fmtDuration(s.start),
                        style: TextStyle(fontSize: 12, color: scheme.outline, fontFeatures: const [FontFeature.tabularFigures()])),
                  ),
                ),
                if (side) ...[
                  Expanded(child: SelectableText(s.text, style: textStyle)),
                  for (final l in columns.isEmpty ? [''] : columns) ...[
                    const SizedBox(width: 20),
                    Expanded(child: translationCell(s, l)),
                  ],
                ] else
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SelectableText(s.text, style: textStyle),
                      for (final l in columns.isEmpty ? [''] : columns)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: translationCell(s, l, showLabel: columns.length > 1),
                        ),
                    ]),
                  ),
              ]),
            ),
          if (liveTail.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(76, 6, 16, 0),
              child: Row(children: [
                const _Pulse(),
                const SizedBox(width: 10),
                Expanded(child: Text(liveTail, style: textStyle.copyWith(color: scheme.outline))),
              ]),
            ),
        ],
      );
    });
  }
}

class _ColumnLabel extends StatelessWidget {
  const _ColumnLabel(this.text, {required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      style: TextStyle(fontSize: 12, letterSpacing: 0.6, fontWeight: FontWeight.w700, color: color));
}

/// 閃下閃下嘅點，表示聽緊。
class _Pulse extends StatefulWidget {
  const _Pulse();

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _a =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.3, end: 1.0).animate(_a),
        child: Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary, shape: BoxShape.circle),
        ),
      );
}

/// 錄音中嘅紅點。
class RecordingDot extends StatelessWidget {
  const RecordingDot({super.key});

  @override
  Widget build(BuildContext context) => const _RecDot();
}

class _RecDot extends StatefulWidget {
  const _RecDot();

  @override
  State<_RecDot> createState() => _RecDotState();
}

class _RecDotState extends State<_RecDot> with SingleTickerProviderStateMixin {
  late final AnimationController _a =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.35, end: 1.0).animate(_a),
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: Colors.red.shade500, shape: BoxShape.circle),
        ),
      );
}

/// 可以撳 ✕ 收埋嘅提示條。
class NoticeBar extends StatelessWidget {
  const NoticeBar({super.key, required this.text, required this.error, this.onClose});
  final String text;
  final bool error;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = error ? scheme.errorContainer : scheme.tertiaryContainer;
    final fg = error ? scheme.onErrorContainer : scheme.onTertiaryContainer;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Icon(error ? Icons.error_outline : Icons.info_outline, size: 18, color: fg),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontSize: 13)),
        ),
        if (onClose != null)
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: '收埋',
            onPressed: onClose,
            icon: Icon(Icons.close, size: 18, color: fg),
          ),
      ]),
    );
  }
}
