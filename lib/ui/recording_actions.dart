import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/export.dart';
import '../core/models.dart';
import '../core/store.dart';

/// 儲存／匯出一個紀錄：電腦版存去「文件／即時逐字稿」，手機版用分享。
Future<void> saveRecording(BuildContext context, Recording r, ExportFormat f) async {
  try {
    if (Exporter.isDesktop) {
      final file = await Exporter.saveToDocuments(r, f);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('已儲存：${file.path}'),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: '打開資料夾',
          onPressed: () => launchUrl(Uri.file(File(file.path).parent.path)),
        ),
      ));
    } else {
      final file = await Exporter.writeTemp(r, f);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: r.title));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('儲存失敗：$e')));
    }
  }
}

/// 問一問先刪除。刪咗回傳 true。
Future<bool> confirmDelete(BuildContext context, Recording r) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('刪除「${r.title}」？'),
      content: const Text('刪除之後救唔返。想留底可以先儲存。'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('刪除')),
      ],
    ),
  );
  if (ok != true) return false;
  await RecordingStore().delete(r);
  return true;
}

/// 「儲存／刪除」選單。
class RecordingMenu extends StatelessWidget {
  const RecordingMenu({super.key, required this.recording, required this.onDeleted, this.icon});
  final Recording recording;
  final VoidCallback onDeleted;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    final save = Exporter.isDesktop ? '儲存' : '分享';
    return PopupMenuButton<String>(
      tooltip: '儲存或刪除',
      icon: icon ?? const Icon(Icons.more_vert),
      onSelected: (v) async {
        if (v == 'delete') {
          if (await confirmDelete(context, recording)) onDeleted();
        } else {
          await saveRecording(context, recording, ExportFormat.values.byName(v));
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'md', child: Text('$save做 Markdown（.md，有總結同重點）')),
        PopupMenuItem(value: 'txt', child: Text('$save做文字（.txt）')),
        PopupMenuItem(value: 'srt', child: Text('$save做字幕（.srt）')),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'delete', child: Text('刪除紀錄')),
      ],
    );
  }
}
