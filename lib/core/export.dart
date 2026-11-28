import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';

enum ExportFormat { txt, md, srt }

class Exporter {
  static String _ts(Duration d, {bool srt = false}) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = two(d.inHours), m = two(d.inMinutes % 60), s = two(d.inSeconds % 60);
    if (!srt) return d.inHours > 0 ? '$h:$m:$s' : '$m:$s';
    return '$h:$m:$s,${(d.inMilliseconds % 1000).toString().padLeft(3, '0')}';
  }

  static String render(Recording r, ExportFormat f) {
    switch (f) {
      case ExportFormat.txt:
        return r.segments
            .map((s) => '[${_ts(s.start)}] ${s.text}${s.translation != null ? '\n    ${s.translation}' : ''}')
            .join('\n');
      case ExportFormat.srt:
        final b = StringBuffer();
        for (var i = 0; i < r.segments.length; i++) {
          final s = r.segments[i];
          b
            ..writeln(i + 1)
            ..writeln('${_ts(s.start, srt: true)} --> ${_ts(s.end, srt: true)}')
            ..writeln(s.text);
          if (s.translation != null) b.writeln(s.translation);
          b.writeln();
        }
        return b.toString();
      case ExportFormat.md:
        final b = StringBuffer()..writeln('# ${r.title}')..writeln();
        if (r.summary.isNotEmpty) {
          b..writeln('## 總結')..writeln()..writeln(r.summary)..writeln();
        }
        void section(String title, List<String> items) {
          if (items.isEmpty) return;
          b..writeln('## $title')..writeln();
          for (final i in items) {
            b.writeln('- $i');
          }
          b.writeln();
        }

        section('重點', r.keyPoints.points);
        section('決定', r.keyPoints.decisions);
        section('行動項目', r.keyPoints.actionItems);
        section('未解答問題', r.keyPoints.questions);
        b..writeln('## 逐字稿')..writeln();
        for (final s in r.segments) {
          b.writeln('**${_ts(s.start)}** ${s.text}  ');
          if (s.translation != null) b.writeln('_${s.translation}_  ');
        }
        return b.toString();
    }
  }

  /// 電腦版：存去「文件／即時逐字稿」資料夾，回傳檔案。
  static Future<File> saveToDocuments(Recording r, ExportFormat f) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}即時逐字稿');
    await dir.create(recursive: true);
    final safe = r.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final file = File('${dir.path}${Platform.pathSeparator}$safe.${f.name}');
    await file.writeAsString(render(r, f));
    return file;
  }

  /// 將錄音、逐字稿、分析包埋做一個 zip，存去「文件／即時逐字稿」。
  static Future<File> saveBundle(Recording r, {File? audio, Directory? into}) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = into ?? Directory('${docs.path}${Platform.pathSeparator}即時逐字稿');
    await dir.create(recursive: true);
    final safe = r.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final path = '${dir.path}${Platform.pathSeparator}$safe.zip';
    final zip = ZipFileEncoder()..create(path);
    zip.addArchiveFile(ArchiveFile.string('$safe 逐字稿同分析.md', render(r, ExportFormat.md)));
    zip.addArchiveFile(ArchiveFile.string('$safe 逐字稿.txt', render(r, ExportFormat.txt)));
    zip.addArchiveFile(ArchiveFile.string('$safe 字幕.srt', render(r, ExportFormat.srt)));
    if (audio != null && await audio.exists()) await zip.addFile(audio, '$safe 錄音.wav');
    await zip.close();
    return File(path);
  }

  static bool get isDesktop => Platform.isWindows || Platform.isMacOS || Platform.isLinux;

  static Future<File> writeTemp(Recording r, ExportFormat f) async {
    final dir = await getTemporaryDirectory();
    final safe = r.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final file = File('${dir.path}/$safe.${f.name}');
    await file.writeAsString(render(r, f));
    return file;
  }
}
