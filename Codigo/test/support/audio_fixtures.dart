import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

Uint8List makePulsedWav({
  double bpm = 120,
  int durationSeconds = 8,
  int sampleRate = 8000,
  String? title = 'Generated Rhythm',
  String? artist = 'Test Artist',
  bool silent = false,
  int amplitude = 26000,
}) {
  final frameCount = sampleRate * durationSeconds;
  final samples = ByteData(frameCount * 2);
  final samplesPerBeat = (sampleRate * 60 / bpm).round();
  final pulseLength = sampleRate ~/ 25;
  for (var index = 0; index < frameCount; index++) {
    final beatPosition = index % samplesPerBeat;
    final sample = !silent && beatPosition < pulseLength
        ? (math.sin(2 * math.pi * 140 * beatPosition / sampleRate) * amplitude)
              .round()
        : 0;
    samples.setInt16(index * 2, sample, Endian.little);
  }

  return _wrapPcmWav(
    samples: samples.buffer.asUint8List(),
    sampleRate: sampleRate,
    title: title,
    artist: artist,
  );
}

Uint8List makeTonalWav({
  required List<double> frequenciesHz,
  int durationSeconds = 4,
  int sampleRate = 8000,
  String? title,
  String? artist,
  int amplitude = 16000,
}) {
  final frameCount = sampleRate * durationSeconds;
  final samples = ByteData(frameCount * 2);
  final perVoice = amplitude / math.max(1, frequenciesHz.length);
  for (var index = 0; index < frameCount; index++) {
    var sum = 0.0;
    for (final freq in frequenciesHz) {
      sum += math.sin(2 * math.pi * freq * index / sampleRate);
    }
    samples.setInt16(
      index * 2,
      (sum * perVoice).round().clamp(-32767, 32767),
      Endian.little,
    );
  }
  return _wrapPcmWav(
    samples: samples.buffer.asUint8List(),
    sampleRate: sampleRate,
    title: title,
    artist: artist,
  );
}

Uint8List _wrapPcmWav({
  required Uint8List samples,
  required int sampleRate,
  String? title,
  String? artist,
}) {
  final format = ByteData(16)
    ..setUint16(0, 1, Endian.little)
    ..setUint16(2, 1, Endian.little)
    ..setUint32(4, sampleRate, Endian.little)
    ..setUint32(8, sampleRate * 2, Endian.little)
    ..setUint16(12, 2, Endian.little)
    ..setUint16(14, 16, Endian.little);
  final formatChunk = _chunk('fmt ', format.buffer.asUint8List());
  final infoBuilder = BytesBuilder(copy: false)..add(ascii.encode('INFO'));
  final titleChunk = _infoChunk('INAM', title);
  if (titleChunk != null) infoBuilder.add(titleChunk);
  final artistChunk = _infoChunk('IART', artist);
  if (artistChunk != null) infoBuilder.add(artistChunk);
  final infoBytes = infoBuilder.takeBytes();
  final infoChunk = infoBytes.length > 4
      ? _chunk('LIST', infoBytes)
      : Uint8List(0);
  final audioChunk = _chunk('data', samples);
  final fileSize =
      12 + formatChunk.length + infoChunk.length + audioChunk.length;
  final header = BytesBuilder(copy: false)
    ..add(ascii.encode('RIFF'))
    ..add(_uint32(fileSize - 8))
    ..add(ascii.encode('WAVE'))
    ..add(formatChunk)
    ..add(infoChunk)
    ..add(audioChunk);
  return header.takeBytes();
}

Uint8List? _infoChunk(String id, String? value) {
  if (value == null || value.isEmpty) return null;
  final text = [...ascii.encode(value), 0];
  return _chunk(id, Uint8List.fromList(text));
}

Uint8List _chunk(String id, Uint8List data) {
  final builder = BytesBuilder(copy: false)
    ..add(ascii.encode(id))
    ..add(_uint32(data.length))
    ..add(data);
  if (data.length.isOdd) builder.addByte(0);
  return builder.takeBytes();
}

Uint8List _uint32(int value) =>
    (ByteData(4)..setUint32(0, value, Endian.little)).buffer.asUint8List();
