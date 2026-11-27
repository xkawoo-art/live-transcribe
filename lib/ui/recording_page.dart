import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/export.dart';
import '../core/models.dart';
import '../core/store.dart';
import 'widgets.dart';

class RecordingPage extends StatelessWidget {
  const RecordingPage({super.key, required this.recording});
  final Recording recording;

  Future<void> _export(BuildContext context, ExportFormat f) async {
    final file = await Exporter.writeTemp(recording, f);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: recording.title));
  }

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: Exporter.render(recording, ExportFormat.md)));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已複製（Markdown）')));
    }
  }

  Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('刪除呢個紀錄？'),
        content: const Text('刪除之後救唔返。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('刪除')),
        ],
      ),
    );
    if (ok == true) {
      await RecordingStore().delete(recording);
      if (context.mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(recording.title),
          actions: [
            IconButton(tooltip: '複製', icon: const Icon(Icons.copy), onPressed: () => _copy(context)),
            PopupMenuButton<String>(
              tooltip: '匯出',
              icon: const Icon(Icons.ios_share),
              onSelected: (v) {
                if (v == 'delete') {
                  _delete(context);
                } else {
                  _export(context, ExportFormat.values.byName(v));
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'md', child: Text('匯出 Markdown（.md）')),
                PopupMenuItem(value: 'txt', child: Text('匯出文字（.txt）')),
                PopupMenuItem(value: 'srt', child: Text('匯出字幕（.srt）')),
                PopupMenuDivider(),
                PopupMenuItem(value: 'delete', child: Text('刪除紀錄')),
              ],
            ),
          ],
          bottom: const TabBar(tabs: [Tab(text: '總結'), Tab(text: '重點'), Tab(text: '逐字稿')]),
        ),
        body: TabBarView(children: [
          recording.summary.isEmpty
              ? const Center(child: Text('冇總結（可能未設定 AI，或者錄音太短）。'))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: SelectableText(recording.summary, style: const TextStyle(fontSize: 16, height: 1.5)),
                ),
          KeyPointsView(keyPoints: recording.keyPoints, emptyText: '冇重點。'),
          SegmentList(segments: recording.segments),
        ]),
        bottomNavigationBar: Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            '${fmtDuration(recording.duration)} · ${recording.language} · ${recording.engineLabel}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ),
    );
  }
}
