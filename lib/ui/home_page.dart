import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../core/store.dart';
import 'live_page.dart';
import 'recording_actions.dart';
import 'recording_page.dart';
import 'settings_page.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final RecordingStore _store = RecordingStore();
  List<Recording> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final items = await _store.loadAll();
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _openLive() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LivePage()));
    _reload();
  }

  Future<void> _open(Recording r) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RecordingPage(recording: r)));
    _reload();
  }

  static String _date(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.month}月${d.day}日  ${two(d.hour)}:${two(d.minute)}';
  }

  Widget _card(Recording r) {
    final scheme = Theme.of(context).colorScheme;
    final preview = (r.summary.isNotEmpty ? r.summary : r.fullText).replaceAll(RegExp(r'[#*_\n]+'), ' ').trim();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(r),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(12)),
              child: Icon(Icons.forum_outlined, color: scheme.onPrimaryContainer),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_date(r.createdAt), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 4),
                if (preview.isNotEmpty)
                  Text(preview, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4)),
                const SizedBox(height: 8),
                Wrap(spacing: 12, children: [
                  _meta(Icons.schedule, fmtDuration(r.duration)),
                  if (r.language.isNotEmpty) _meta(Icons.translate, r.language),
                  if (r.costUsd != null) _meta(Icons.payments_outlined, 'US\$${r.costUsd!.toStringAsFixed(3)}'),
                ]),
              ]),
            ),
            RecordingMenu(recording: r, onDeleted: _reload),
          ]),
        ),
      ),
    );
  }

  Widget _meta(IconData icon, String text) {
    final c = Theme.of(context).colorScheme.outline;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 14, color: c),
      const SizedBox(width: 4),
      Text(text, style: TextStyle(fontSize: 12, color: c)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: const Text('會議助手'),
        actions: [
          IconButton(
            tooltip: '設定',
            icon: const Icon(Icons.tune),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsPage())),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
                        child: Icon(Icons.mic_none_rounded, size: 44, color: scheme.onPrimaryContainer),
                      ),
                      const SizedBox(height: 20),
                      Text('開會即時出逐字稿、翻譯同重點', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Text('第一次用請先去「設定」貼上 OpenAI API key。',
                          style: TextStyle(color: scheme.onSurfaceVariant)),
                    ]),
                  ),
                )
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 112),
                      itemCount: _items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) => _card(_items[i]),
                    ),
                  ),
                ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openLive,
        shape: const StadiumBorder(),
        icon: const Icon(Icons.mic_rounded),
        label: const Text('開始會議', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }
}
