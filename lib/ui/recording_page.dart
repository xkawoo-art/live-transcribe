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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已複製（Markdown）')));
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
            RecordingMenu(
              recording: recording,
              icon: const Icon(Icons.save_alt),
              onDeleted: () => Navigator.of(context).pop(),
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
            '${fmtDuration(recording.duration)} · ${recording.language} · ${recording.engineLabel}'
            '${recording.costUsd != null ? ' · 估算費用 US\$${recording.costUsd!.toStringAsFixed(3)}' : ''}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ),
    );
  }
}
