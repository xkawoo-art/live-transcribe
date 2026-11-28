import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'models.dart';

/// 每個紀錄存成一個 JSON 檔（加一個錄音 WAV），放喺 App 自己嘅資料夾，唔會上傳。
class RecordingStore {
  Future<Directory> _dir() async {
    final base = await getApplicationSupportDirectory();
    final d = Directory('${base.path}${Platform.pathSeparator}recordings');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  /// 錄音檔嘅位置（未必存在）。
  Future<File> audioFile(String id) async {
    final d = await _dir();
    return File('${d.path}${Platform.pathSeparator}$id.wav');
  }

  Future<List<Recording>> loadAll() async {
    final d = await _dir();
    final list = <Recording>[];
    await for (final f in d.list()) {
      if (f is File && f.path.endsWith('.json')) {
        try {
          final j = jsonDecode(await f.readAsString());
          if (j is Map<String, dynamic>) list.add(Recording.fromJson(j));
        } catch (_) {
          // 壞咗嘅檔案跳過
        }
      }
    }
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  Future<void> save(Recording r) async {
    final d = await _dir();
    await File('${d.path}${Platform.pathSeparator}${r.id}.json').writeAsString(jsonEncode(r.toJson()));
  }

  Future<void> delete(Recording r) async {
    final d = await _dir();
    for (final f in [File('${d.path}${Platform.pathSeparator}${r.id}.json'), await audioFile(r.id)]) {
      if (await f.exists()) await f.delete();
    }
  }
}
