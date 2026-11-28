import 'package:material_ui/material_ui.dart';

import '../live/live_controller.dart';
import 'recording_page.dart';
import 'widgets.dart';

class LivePage extends StatefulWidget {
  const LivePage({super.key});

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  final LiveController _c = LiveController();
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _c.addListener(_onChange);
    _c.start();
  }

  void _onChange() {
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
    final saved = _c.saved;
    if (_c.state == LiveState.done && saved != null) {
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => RecordingPage(recording: saved)));
    }
  }

  @override
  void dispose() {
    _c.removeListener(_onChange);
    _c.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Widget _progress(String text, double value) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: value, minHeight: 6)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final recording = _c.state == LiveState.recording;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final engines = [_c.speechLabel, _c.aiLabel].where((s) => s.isNotEmpty).join('  ·  ');

    final transcriptPanel = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const PanelHeader(icon: Icons.subject, title: '逐字稿同翻譯'),
      Expanded(child: SegmentList(segments: _c.segments, liveTail: _c.pendingText, controller: _scroll)),
    ]);
    final pointsPanel = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const PanelHeader(icon: Icons.auto_awesome_outlined, title: '即時重點'),
      Expanded(child: KeyPointsView(keyPoints: _c.keyPoints)),
    ]);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Row(children: [
          if (recording) ...[const RecordingDot(), const SizedBox(width: 10)],
          Text(recording ? fmtDuration(_c.elapsed) : (_c.status.isEmpty ? '準備緊…' : _c.status),
              style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
          if (recording) ...[
            const SizedBox(width: 12),
            Text('錄音中', style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant, fontWeight: FontWeight.w400)),
          ],
        ]),
        actions: [
          if (_c.showsCost)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Tooltip(
                message: '估算費用（聽寫＋翻譯＋重點），以 OpenAI 帳單為準',
                child: Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(Icons.payments_outlined, size: 16, color: scheme.primary),
                  label: Text('約 ${_c.costLabel}'),
                ),
              ),
            ),
        ],
        bottom: engines.isEmpty
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(22),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(engines, style: TextStyle(fontSize: 12, color: scheme.outline)),
                  ),
                ),
              ),
      ),
      body: Column(
        children: [
          if (_c.error != null) NoticeBar(text: _c.error!, error: true, onClose: _c.dismissError),
          if (_c.aiWarning != null) NoticeBar(text: _c.aiWarning!, error: false, onClose: _c.dismissWarning),
          if (_c.speechDownload != null && _c.speechDownload! < 1)
            _progress('下載語音模型 ${(100 * _c.speechDownload!).toStringAsFixed(0)}%（只係第一次）', _c.speechDownload!),
          if (_c.modelDownload != null && _c.modelDownload! < 1)
            _progress('下載本機 AI 模型 ${(100 * _c.modelDownload!).toStringAsFixed(0)}%', _c.modelDownload!),
          if (_c.state == LiveState.starting || _c.state == LiveState.finishing)
            const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: wide
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(flex: 7, child: Card(clipBehavior: Clip.antiAlias, child: transcriptPanel)),
                      const SizedBox(width: 12),
                      Expanded(flex: 3, child: Card(clipBehavior: Clip.antiAlias, child: pointsPanel)),
                    ]),
                  )
                : DefaultTabController(
                    length: 2,
                    child: Column(children: [
                      const TabBar(tabs: [Tab(text: '逐字稿'), Tab(text: '重點')]),
                      Expanded(child: TabBarView(children: [transcriptPanel, pointsPanel])),
                    ]),
                  ),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: recording
          ? FloatingActionButton.extended(
              onPressed: _c.stop,
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
              icon: const Icon(Icons.stop_rounded),
              label: const Text('停止並總結', style: TextStyle(fontWeight: FontWeight.w600)),
            )
          : null,
    );
  }
}
