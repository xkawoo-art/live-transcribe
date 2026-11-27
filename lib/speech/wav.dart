import 'dart:typed_data';

/// 將 16 kHz 單聲道 PCM16 包成 WAV 檔，雲端語音 API 要用。
Uint8List pcm16ToWav(Uint8List pcm, {int sampleRate = 16000, int channels = 1}) {
  final byteRate = sampleRate * channels * 2;
  final header = ByteData(44);
  void ascii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      header.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  header.setUint32(4, 36 + pcm.length, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little);
  header.setUint16(22, channels, Endian.little);
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, byteRate, Endian.little);
  header.setUint16(32, channels * 2, Endian.little);
  header.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  header.setUint32(40, pcm.length, Endian.little);
  return Uint8List.fromList([...header.buffer.asUint8List(), ...pcm]);
}

/// 粗略計音量（RMS，0 至 1），用嚟跳過靜音段，慳雲端費用。
double pcm16Rms(Uint8List pcm) {
  if (pcm.length < 2) return 0;
  final data = ByteData.sublistView(pcm);
  var sum = 0.0;
  final n = pcm.length ~/ 2;
  for (var i = 0; i < n; i++) {
    final v = data.getInt16(i * 2, Endian.little) / 32768.0;
    sum += v * v;
  }
  final mean = sum / n;
  return mean <= 0 ? 0 : _sqrt(mean);
}

double _sqrt(double x) {
  var r = x;
  for (var i = 0; i < 20; i++) {
    r = 0.5 * (r + x / r);
  }
  return r;
}
