import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/export.dart';
import '../core/models.dart';
import '../core/store.dart';

void _toast(ScaffoldMessengerState m, String text, {String? folder}) {
  m.showSnackBar(SnackBar(
    content: Text(text),
    duration: const Duration(seconds: 8),
    action: folder == null
        ? null
        : SnackBarAction(label: '打開資料夾', onPressed: () => launchUrl(Uri.file(folder))),
  ));
}

/// 儲存一個或者幾個紀錄：每個變成一個 zip（錄音＋逐字稿＋分析）。
Future<void> saveBundles(BuildContext context, List<Recording> items) async {
  final m = ScaffoldMessenger.of(context);
  if (items.isEmpty) return;
  try {
    final store = RecordingStore();
    final files = <File>[];
    final tmp = Exporter.isDesktop ? null : await getTemporaryDirectory();
    for (final r in items) {
      files.add(await Exporter.saveBundle(r, audio: await store.audioFile(r.id), into: tmp));
    }
    if (Exporter.isDesktop) {
      final folder = files.first.parent.path;
      _toast(m, items.length == 1 ? '已儲存：${files.first.path}' : '已儲存 ${items.length} 個紀錄去 $folder',
          folder: folder);
    } else {
      await SharePlus.instance.share(ShareParams(files: [for (final f in files) XFile(f.path)]));
    }
  } catch (e) {
    _toast(m, '儲存失敗：$e');
  }
}

/// 只儲存某一種格式（.md／.txt／.srt）。
Future<void> saveRecording(BuildContext context, Recording r, ExportFormat f) async {
  final m = ScaffoldMessenger.of(context);
  try {
    if (Exporter.isDesktop) {
      final file = await Exporter.saveToDocuments(r, f);
      _toast(m, '已儲存：${file.path}', folder: file.parent.path);
    } else {
      final file = await Exporter.writeTemp(r, f);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: r.title));
    }
  } catch (e) {
    _toast(m, '儲存失敗：$e');
  }
}

/// 用電腦預設嘅播放器開錄音。
Future<void> playAudio(BuildContext context, Recording r) async {
  final m = ScaffoldMessenger.of(context);
  final f = await RecordingStore().audioFile(r.id);
  if (!await f.exists()) {
    _toast(m, '呢個紀錄冇錄音檔（舊版錄嘅）。');
    return;
  }
  await launchUrl(Uri.file(f.path));
}

/// 問一問先刪除一個或者幾個。刪咗回傳 true。
Future<bool> confirmDeleteMany(BuildContext context, List<Recording> items) async {
  if (items.isEmpty) return false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(Icons.delete_outline),
      title: Text(items.length == 1 ? '刪除「${items.first.title}」？' : '刪除 ${items.length} 個紀錄？'),
      content: const Text('錄音、逐字稿同分析會一齊刪除，救唔返。想留底可以先儲存。'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('取消')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error),
          onPressed: () => Navigator.pop(c, true),
          child: const Text('刪除'),
        ),
      ],
    ),
  );
  if (ok != true) return false;
  final store = RecordingStore();
  for (final r in items) {
    await store.delete(r);
  }
  return true;
}

Future<bool> confirmDelete(BuildContext context, Recording r) => confirmDeleteMany(context, [r]);

/// 單個紀錄嘅「⋯」選單。
class RecordingMenu extends StatelessWidget {
  const RecordingMenu({super.key, required this.recording, required this.onDeleted, this.icon});
  final Recording recording;
  final VoidCallback onDeleted;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    PopupMenuItem<String> item(String v, IconData i, String t) =>
        PopupMenuItem(value: v, child: Row(children: [Icon(i, size: 20), const SizedBox(width: 12), Text(t)]));
    return PopupMenuButton<String>(
      tooltip: '更多',
      icon: icon ?? const Icon(Icons.more_horiz),
      onSelected: (v) async {
        switch (v) {
          case 'bundle':
            await saveBundles(context, [recording]);
          case 'play':
            await playAudio(context, recording);
          case 'delete':
            if (await confirmDelete(context, recording)) onDeleted();
          default:
            await saveRecording(context, recording, ExportFormat.values.byName(v));
        }
      },
      itemBuilder: (_) => [
        item('bundle', Icons.folder_zip_outlined, '儲存全部（錄音＋逐字稿＋分析）'),
        if (recording.hasAudio) item('play', Icons.play_circle_outline, '播放錄音'),
        const PopupMenuDivider(),
        item('md', Icons.description_outlined, '只存文件（.md）'),
        item('txt', Icons.notes, '只存文字（.txt）'),
        item('srt', Icons.subtitles_outlined, '只存字幕（.srt）'),
        const PopupMenuDivider(),
        item('delete', Icons.delete_outline, '刪除'),
      ],
    );
  }
}
