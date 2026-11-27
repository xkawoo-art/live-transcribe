import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'models.dart';

/// 每個紀錄存成一個 JSON 檔，放喺 App 自己嘅資料夾，唔會上傳。
class RecordingStore {
  Future<Directory> _dir() async {
    final base = await getApplicationSupportDirectory();
    final d = Directory('${base.path}/recordings');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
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
    await File('${d.path}/${r.id}.json').writeAsString(jsonEncode(r.toJson()));
  }

  Future<void> delete(Recording r) async {
    final d = await _dir();
    final f = File('${d.path}/${r.id}.json');
    if (await f.exists()) await f.delete();
  }
}
