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
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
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

  @override
  Widget build(BuildContext context) {
    final recording = _c.state == LiveState.recording;
    final wide = MediaQuery.sizeOf(context).width >= 800;
    final transcriptView = SegmentList(segments: _c.segments, liveTail: _c.pendingText, controller: _scroll);
    final pointsView = KeyPointsView(keyPoints: _c.keyPoints);

    return Scaffold(
      appBar: AppBar(
        title: Text(recording ? '錄音中 ${fmtDuration(_c.elapsed)}' : _c.status),
        actions: [
          if (_c.showsCost)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Tooltip(
                  message: '估算費用（聽寫＋翻譯＋重點），以 OpenAI 帳單為準',
                  child: Chip(avatar: const Icon(Icons.payments_outlined, size: 18), label: Text('約 ${_c.costLabel}')),
                ),
              ),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(24),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              [_c.speechLabel, _c.aiLabel].where((s) => s.isNotEmpty).join(' · '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          if (_c.error != null) _Banner(text: _c.error!, color: Theme.of(context).colorScheme.errorContainer),
          if (_c.aiWarning != null) _Banner(text: _c.aiWarning!, color: Theme.of(context).colorScheme.tertiaryContainer),
          if (_c.speechDownload != null && _c.speechDownload! < 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(children: [
                Text('下載語音模型 ${(100 * _c.speechDownload!).toStringAsFixed(0)}%（只係第一次，之後唔使）'),
                LinearProgressIndicator(value: _c.speechDownload),
              ]),
            ),
          if (_c.modelDownload != null && _c.modelDownload! < 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(children: [
                Text('下載本機 AI 模型 ${(100 * _c.modelDownload!).toStringAsFixed(0)}%'),
                LinearProgressIndicator(value: _c.modelDownload),
              ]),
            ),
          if (_c.state == LiveState.starting || _c.state == LiveState.finishing) const LinearProgressIndicator(),
          Expanded(
            child: wide
                ? Row(children: [
                    Expanded(flex: 3, child: transcriptView),
                    const VerticalDivider(width: 1),
                    Expanded(flex: 2, child: pointsView),
                  ])
                : DefaultTabController(
                    length: 2,
                    child: Column(children: [
                      const TabBar(tabs: [Tab(text: '逐字稿'), Tab(text: '重點')]),
                      Expanded(child: TabBarView(children: [transcriptView, pointsView])),
                    ]),
                  ),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: recording
          ? FloatingActionButton.extended(
              onPressed: _c.stop,
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
              icon: const Icon(Icons.stop),
              label: const Text('停止並總結'),
            )
          : null,
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: color,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Text(text),
      );
}
