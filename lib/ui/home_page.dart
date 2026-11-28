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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('即時逐字稿'),
        actions: [
          IconButton(
            tooltip: '設定',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsPage())),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? const Center(child: Text('未有紀錄。撳右下角開始錄音。'))
              : ListView.separated(
                  itemCount: _items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final r = _items[i];
                    final preview = r.summary.isNotEmpty ? r.summary : r.fullText;
                    return ListTile(
                      title: Text(r.title),
                      subtitle: Text(
                        '${fmtDuration(r.duration)} · ${r.language}\n${preview.replaceAll('\n', ' ')}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      isThreeLine: true,
                      trailing: RecordingMenu(recording: r, onDeleted: _reload),
                      onTap: () => _open(r),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openLive,
        icon: const Icon(Icons.mic),
        label: const Text('開始錄音'),
      ),
    );
  }
}
