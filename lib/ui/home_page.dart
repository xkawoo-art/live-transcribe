import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../core/store.dart';
import 'live_page.dart';
import 'recording_actions.dart';
import 'recording_page.dart';
import 'settings_page.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.initialItems});

  /// 測試用：直接俾紀錄，唔讀檔。
  final List<Recording>? initialItems;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final RecordingStore _store = RecordingStore();
  List<Recording> _items = [];
  bool _loading = true;
  bool _selecting = false;
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    if (widget.initialItems != null) {
      _items = widget.initialItems!;
      _loading = false;
    } else {
      _reload();
    }
  }

  Future<void> _reload() async {
    final items = await _store.loadAll();
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
      _selected.removeWhere((id) => !items.any((r) => r.id == id));
      if (_selected.isEmpty) _selecting = false;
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

  void _toggle(Recording r) => setState(() {
        _selecting = true;
        _selected.contains(r.id) ? _selected.remove(r.id) : _selected.add(r.id);
      });

  void _exitSelection() => setState(() {
        _selecting = false;
        _selected.clear();
      });

  List<Recording> get _chosen => _items.where((r) => _selected.contains(r.id)).toList();

  Future<void> _saveChosen() async {
    await saveBundles(context, _chosen);
    _exitSelection();
  }

  Future<void> _deleteChosen() async {
    if (await confirmDeleteMany(context, _chosen)) {
      _selected.clear();
      _reload();
    }
  }

  static String _group(DateTime d) {
    final now = DateTime.now();
    final day = DateTime(d.year, d.month, d.day);
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return '今日';
    if (diff == 1) return '琴日';
    if (diff < 7) return '呢個星期';
    return '${d.year} 年 ${d.month} 月';
  }

  static String _time(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.month}月${d.day}日 · ${two(d.hour)}:${two(d.minute)}';
  }

  Widget _card(Recording r) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _selected.contains(r.id);
    final preview = (r.summary.isNotEmpty ? r.summary : r.fullText).replaceAll(RegExp(r'[#*_>\-\n]+'), ' ').trim();
    final points = r.keyPoints.points.length + r.keyPoints.decisions.length + r.keyPoints.actionItems.length;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        color: selected ? scheme.primaryContainer.withValues(alpha: 0.55) : scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: selected ? scheme.primary : scheme.outlineVariant.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(color: scheme.shadow.withValues(alpha: 0.04), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _selecting ? _toggle(r) : _open(r),
          onLongPress: () => _toggle(r),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                child: _selecting
                    ? Padding(
                        key: const ValueKey('check'),
                        padding: const EdgeInsets.only(top: 6, right: 4),
                        child: Icon(selected ? Icons.check_circle : Icons.radio_button_unchecked,
                            color: selected ? scheme.primary : scheme.outline),
                      )
                    : Container(
                        key: const ValueKey('icon'),
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [scheme.primary, scheme.tertiary],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(r.hasAudio ? Icons.graphic_eq : Icons.notes, color: Colors.white, size: 22),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_time(r.createdAt), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 4),
                  Text(preview.isEmpty ? '（冇內容）' : preview,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: scheme.onSurfaceVariant, height: 1.45, fontSize: 13.5)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    _tag(Icons.schedule, fmtDuration(r.duration)),
                    if (r.language.isNotEmpty) _tag(Icons.translate, r.language),
                    if (points > 0) _tag(Icons.auto_awesome_outlined, '$points 個重點'),
                    if (r.costUsd != null) _tag(Icons.payments_outlined, 'US\$${r.costUsd!.toStringAsFixed(2)}'),
                  ]),
                ]),
              ),
              if (!_selecting) RecordingMenu(recording: r, onDeleted: _reload),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _tag(IconData icon, String text) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: scheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
      ]),
    );
  }

  List<Widget> _listChildren() {
    final out = <Widget>[];
    String? last;
    for (final r in _items) {
      final g = _group(r.createdAt);
      if (g != last) {
        out.add(Padding(
          padding: EdgeInsets.fromLTRB(4, last == null ? 4 : 18, 4, 8),
          child: Text(g,
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ));
        last = g;
      }
      out.add(Padding(padding: const EdgeInsets.only(bottom: 10), child: _card(r)));
    }
    return out;
  }

  PreferredSizeWidget _appBar() {
    final scheme = Theme.of(context).colorScheme;
    if (_selecting) {
      final all = _selected.length == _items.length;
      return AppBar(
        backgroundColor: scheme.primaryContainer.withValues(alpha: 0.6),
        leading: IconButton(tooltip: '取消', icon: const Icon(Icons.close), onPressed: _exitSelection),
        title: Text('已揀 ${_selected.length} 個'),
        actions: [
          TextButton.icon(
            onPressed: () => setState(() {
              all ? _selected.clear() : _selected.addAll(_items.map((r) => r.id));
            }),
            icon: Icon(all ? Icons.deselect : Icons.select_all),
            label: Text(all ? '全部取消' : '全選'),
          ),
          IconButton(
            tooltip: '儲存（每個一個 zip：錄音＋逐字稿＋分析）',
            onPressed: _selected.isEmpty ? null : _saveChosen,
            icon: const Icon(Icons.download_outlined),
          ),
          IconButton(
            tooltip: '刪除',
            onPressed: _selected.isEmpty ? null : _deleteChosen,
            icon: const Icon(Icons.delete_outline),
          ),
          const SizedBox(width: 8),
        ],
      );
    }
    return AppBar(
      titleSpacing: 24,
      toolbarHeight: 72,
      title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('會議助手', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        Text('即時逐字稿 · 翻譯 · 重點', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
      ]),
      actions: [
        if (_items.isNotEmpty)
          TextButton.icon(
            onPressed: () => setState(() => _selecting = true),
            icon: const Icon(Icons.checklist),
            label: const Text('選擇'),
          ),
        IconButton(
          tooltip: '設定',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsPage())),
        ),
        const SizedBox(width: 12),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: _appBar(),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [scheme.primary, scheme.tertiary]),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.mic_none_rounded, size: 48, color: Colors.white),
                      ),
                      const SizedBox(height: 24),
                      Text('開會即時出逐字稿、翻譯同重點',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Text('第一次用請先去「設定」貼上 OpenAI API key。', style: TextStyle(color: scheme.onSurfaceVariant)),
                    ]),
                  ),
                )
              : Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 860),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
                      children: _listChildren(),
                    ),
                  ),
                ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: _selecting
          ? null
          : FloatingActionButton.extended(
              onPressed: _openLive,
              elevation: 2,
              shape: const StadiumBorder(),
              icon: const Icon(Icons.mic_rounded),
              label: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('開始會議', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              ),
            ),
    );
  }
}
