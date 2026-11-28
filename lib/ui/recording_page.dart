import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/export.dart';
import '../core/models.dart';
import 'recording_actions.dart';
import 'widgets.dart';

class RecordingPage extends StatelessWidget {
  const RecordingPage({super.key, required this.recording});
  final Recording recording;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: Exporter.render(recording, ExportFormat.md)));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已複製全部內容')));
    }
  }

  static String _date(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year} 年 ${d.month} 月 ${d.day} 日  ${two(d.hour)}:${two(d.minute)}';
  }

  Widget _meta(BuildContext context, IconData icon, String text) {
    final scheme = Theme.of(context).colorScheme;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 15, color: scheme.onSurfaceVariant),
      const SizedBox(width: 5),
      Text(text, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final r = recording;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          actions: [
            RecordingMenu(recording: r, onDeleted: () => Navigator.of(context).pop()),
            const SizedBox(width: 8),
          ],
        ),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_date(r.createdAt),
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 16, runSpacing: 6, children: [
                    _meta(context, Icons.schedule, fmtDuration(r.duration)),
                    if (r.language.isNotEmpty) _meta(context, Icons.translate, r.language),
                    if (r.costUsd != null) _meta(context, Icons.payments_outlined, '約 US\$${r.costUsd!.toStringAsFixed(3)}'),
                    if (r.engineLabel.isNotEmpty) _meta(context, Icons.memory, r.engineLabel),
                  ]),
                  const SizedBox(height: 16),
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    FilledButton.icon(
                      onPressed: () => saveBundles(context, [r]),
                      icon: const Icon(Icons.folder_zip_outlined),
                      label: const Text('儲存全部'),
                    ),
                    if (r.hasAudio)
                      OutlinedButton.icon(
                        onPressed: () => playAudio(context, r),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('播放錄音'),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => _copy(context),
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('複製'),
                    ),
                  ]),
                ]),
              ),
              TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                dividerColor: scheme.outlineVariant.withValues(alpha: 0.5),
                tabs: const [Tab(text: '總結'), Tab(text: '重點'), Tab(text: '逐字稿同翻譯')],
              ),
              Expanded(
                child: TabBarView(children: [
                  r.summary.isEmpty
                      ? const EmptyHint(icon: Icons.article_outlined, text: '冇總結（可能未設定 AI，或者錄音太短）。')
                      : SummaryView(markdown: r.summary),
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: KeyPointsView(keyPoints: r.keyPoints, emptyText: '冇重點。'),
                  ),
                  SegmentList(segments: r.segments),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// 將 AI 寫嘅 Markdown 總結（標題、點列）排得靚啲。
class SummaryView extends StatelessWidget {
  const SummaryView({super.key, required this.markdown});
  final String markdown;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    String clean(String s) => s.replaceAll('**', '').replaceAll('__', '').trim();
    final children = <Widget>[];
    for (final raw in markdown.split('\n')) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        children.add(const SizedBox(height: 6));
      } else if (line.startsWith('#')) {
        children.add(Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(clean(line.replaceFirst(RegExp(r'^#+\s*'), '')),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: scheme.primary)),
        ));
      } else if (RegExp(r'^\s*([-*•]|\d+\.)\s+').hasMatch(line)) {
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 6, left: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              margin: const EdgeInsets.only(top: 9, right: 12),
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
            ),
            Expanded(
              child: SelectableText(clean(line.replaceFirst(RegExp(r'^\s*([-*•]|\d+\.)\s+'), '')),
                  style: const TextStyle(fontSize: 15.5, height: 1.6)),
            ),
          ]),
        ));
      } else {
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: SelectableText(clean(line), style: const TextStyle(fontSize: 15.5, height: 1.65)),
        ));
      }
    }
    return ListView(padding: const EdgeInsets.fromLTRB(24, 12, 24, 48), children: children);
  }
}
