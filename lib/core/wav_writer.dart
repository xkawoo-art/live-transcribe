import 'dart:io';
import 'dart:typed_data';

/// 一路錄一路寫 WAV（16-bit PCM），完咗先補返檔頭嘅長度。
class WavWriter {
  WavWriter._(this._file, this.sampleRate);

  final RandomAccessFile _file;
  final int sampleRate;
  int _dataBytes = 0;
  bool _closed = false;
  Future<void> _queue = Future.value();

  static Future<WavWriter> open(String path, {int sampleRate = 16000}) async {
    final f = await File(path).open(mode: FileMode.write);
    await f.writeFrom(_header(0, sampleRate));
    return WavWriter._(f, sampleRate);
  }

  void add(Uint8List pcm) {
    if (_closed) return;
    _dataBytes += pcm.length;
    _queue = _queue.then((_) => _file.writeFrom(pcm));
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _queue;
    await _file.setPosition(0);
    await _file.writeFrom(_header(_dataBytes, sampleRate));
    await _file.close();
  }

  static Uint8List _header(int dataBytes, int sampleRate) {
    final b = ByteData(44);
    void str(int o, String s) {
      for (var i = 0; i < s.length; i++) {
        b.setUint8(o + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    b.setUint32(4, 36 + dataBytes, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    b.setUint32(16, 16, Endian.little);
    b.setUint16(20, 1, Endian.little);
    b.setUint16(22, 1, Endian.little);
    b.setUint32(24, sampleRate, Endian.little);
    b.setUint32(28, sampleRate * 2, Endian.little);
    b.setUint16(32, 2, Endian.little);
    b.setUint16(34, 16, Endian.little);
    str(36, 'data');
    b.setUint32(40, dataBytes, Endian.little);
    return b.buffer.asUint8List();
  }
}
