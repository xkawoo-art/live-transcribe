import 'package:material_ui/material_ui.dart';

import '../core/models.dart';

String fmtDuration(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

/// 重點面板：重點、決定、行動項目、未解答問題。
class KeyPointsView extends StatelessWidget {
  const KeyPointsView({super.key, required this.keyPoints, this.emptyText = '講多一陣就會出重點。'});

  final KeyPoints keyPoints;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    if (keyPoints.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(emptyText, style: TextStyle(color: Theme.of(context).hintColor)),
        ),
      );
    }
    Widget section(String title, IconData icon, List<String> items) {
      if (items.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, size: 18),
              const SizedBox(width: 6),
              Text(title, style: Theme.of(context).textTheme.titleSmall),
            ]),
            const SizedBox(height: 6),
            for (final i in items)
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 4),
                child: Text('•  $i'),
              ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        section('重點', Icons.lightbulb_outline, keyPoints.points),
        section('決定', Icons.check_circle_outline, keyPoints.decisions),
        section('行動項目', Icons.assignment_outlined, keyPoints.actionItems),
        section('未解答問題', Icons.help_outline, keyPoints.questions),
      ],
    );
  }
}

class SegmentList extends StatelessWidget {
  const SegmentList({super.key, required this.segments, this.liveTail = '', this.controller});

  final List<TranscriptSegment> segments;
  final String liveTail;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final hint = Theme.of(context).hintColor;
    final hasTranslation = segments.any((s) => s.translation != null);
    const textStyle = TextStyle(fontSize: 16, height: 1.4);

    Widget translationText(TranscriptSegment s, {bool italic = false}) {
      final t = s.translation;
      if (t == null) return const SizedBox.shrink();
      if (t.isEmpty) return Text('翻譯中…', style: TextStyle(color: hint));
      return SelectableText(t,
          style: italic ? TextStyle(color: hint, fontStyle: FontStyle.italic) : textStyle);
    }

    return LayoutBuilder(builder: (context, box) {
      // 夠闊又有翻譯：左邊原文、右邊譯文。
      final side = hasTranslation && box.maxWidth >= 560;
      return ListView(
        controller: controller,
        padding: const EdgeInsets.all(16),
        children: [
          if (side)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Expanded(child: Text('原文', style: Theme.of(context).textTheme.titleSmall)),
                const SizedBox(width: 16),
                Expanded(child: Text('翻譯', style: Theme.of(context).textTheme.titleSmall)),
              ]),
            ),
          for (final s in segments)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(fmtDuration(s.start), style: TextStyle(fontSize: 12, color: hint)),
                  if (side)
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: SelectableText(s.text, style: textStyle)),
                      const SizedBox(width: 16),
                      Expanded(child: translationText(s)),
                    ])
                  else ...[
                    SelectableText(s.text, style: textStyle),
                    Padding(padding: const EdgeInsets.only(top: 2), child: translationText(s, italic: true)),
                  ],
                ],
              ),
            ),
          if (liveTail.isNotEmpty) Text(liveTail, style: TextStyle(fontSize: 16, height: 1.4, color: hint)),
        ],
      );
    });
  }
}
