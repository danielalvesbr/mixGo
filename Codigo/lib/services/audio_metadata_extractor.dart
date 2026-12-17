import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as path;

class AudioMetadataResult {
  const AudioMetadataResult({
    required this.title,
    required this.titleSource,
    required this.artist,
    required this.artistSource,
    required this.album,
    required this.genre,
    required this.trackNumber,
    required this.year,
    required this.durationSeconds,
    required this.durationSource,
    required this.bpm,
    required this.bpmSource,
    required this.bpmConfidence,
    required this.energy,
    required this.energySource,
    required this.key,
    required this.keySource,
    required this.coverImage,
    required this.analysisStatus,
  });

  final String title;
  final String titleSource;
  final String? artist;
  final String artistSource;
  final String? album;
  final String? genre;
  final int? trackNumber;
  final int? year;
  final int? durationSeconds;
  final String durationSource;
  final int? bpm;
  final String bpmSource;
  final double? bpmConfidence;
  final int? energy;
  final String energySource;
  final String? key;
  final String keySource;
  final Uint8List? coverImage;
  final String analysisStatus;
}

class AudioMetadataExtractor {
  AudioMetadataExtractor._();

  static const supportedExtensions = {
    '.aac',
    '.flac',
    '.m4a',
    '.mp3',
    '.ogg',
    '.wav',
  };

  static void validate(String fileName, Uint8List bytes) {
    if (bytes.isEmpty) {
      throw const FormatException('O arquivo de áudio está vazio.');
    }

    final extension = path.extension(fileName).toLowerCase();
    if (!supportedExtensions.contains(extension)) {
      throw const FormatException('Formato de áudio não suportado.');
    }

    final valid = switch (extension) {
      '.wav' => _readWav(bytes) != null,
      '.mp3' => _readMp3Frames(bytes) != null,
      '.aac' => _readAacFrames(bytes) != null,
      '.m4a' => _hasMp4FileType(bytes),
      '.flac' => _startsWithAscii(bytes, 0, 'fLaC'),
      '.ogg' => _startsWithAscii(bytes, 0, 'OggS'),
      _ => false,
    };
    if (!valid) {
      throw const FormatException('O arquivo não contém áudio válido.');
    }
  }

  static AudioMetadataResult extract(String fileName, Uint8List bytes) {
    final fallbackTitle = _fallbackTitle(fileName);
    final result = _MutableMetadata()
      ..title = fallbackTitle
      ..titleSource = 'filename'
      ..analysisStatus = 'unsupported';

    final id3 = _readId3(bytes);
    result.merge(id3);

    switch (path.extension(fileName).toLowerCase()) {
      case '.wav':
        final wav = _readWav(bytes);
        if (wav != null) {
          result.durationSeconds = wav.durationSeconds;
          result.durationSource = 'container';
          _readWavInfo(bytes, wav, result);
          if (result.bpm == null || result.energy == null || result.key == null) {
            final analysis = _analyzePcmWav(bytes, wav);
            if (result.bpm == null && analysis.bpm != null) {
              result.bpm = analysis.bpm;
              result.bpmSource = 'estimated';
              result.bpmConfidence = analysis.bpmConfidence;
            }
            if (result.energy == null && analysis.energy != null) {
              result.energy = analysis.energy;
              result.energySource = 'estimated';
            }
            if (result.key == null && analysis.key != null) {
              result.key = analysis.key;
              result.keySource = 'estimated';
            }
            result.analysisStatus = result.bpm != null ||
                    result.energy != null ||
                    result.key != null
                ? (result.bpm != null && result.energy != null
                      ? 'completed'
                      : 'partial')
                : 'partial';
          } else {
            result.analysisStatus = 'metadata_only';
          }
        } else {
          result.analysisStatus = 'failed';
        }
      case '.mp3':
        final frames = _readMp3Frames(bytes);
        if (frames != null) {
          result.durationSeconds = frames.durationSeconds;
          result.durationSource = 'container';
        }
        result.analysisStatus = result.bpm == null ? 'unsupported' : 'partial';
      case '.aac':
        final frames = _readAacFrames(bytes);
        if (frames != null) {
          result.durationSeconds = frames.durationSeconds;
          result.durationSource = 'container';
        }
        result.analysisStatus = result.bpm == null ? 'unsupported' : 'partial';
      case '.m4a':
        final mp4 = _readMp4Metadata(bytes);
        result.durationSeconds = mp4.durationSeconds;
        if (mp4.durationSeconds != null) result.durationSource = 'container';
        result.merge(mp4.metadata);
        result.analysisStatus = result.bpm == null ? 'unsupported' : 'partial';
      case '.flac':
        final flac = _readFlacMetadata(bytes);
        result.durationSeconds = flac.durationSeconds;
        if (flac.durationSeconds != null) result.durationSource = 'container';
        result.merge(flac.metadata);
        result.analysisStatus = result.bpm == null ? 'unsupported' : 'partial';
      case '.ogg':
        final ogg = _readOggMetadata(bytes);
        result.durationSeconds = ogg.durationSeconds;
        if (ogg.durationSeconds != null) result.durationSource = 'container';
        result.merge(ogg.metadata);
        result.analysisStatus = result.bpm == null ? 'unsupported' : 'partial';
    }

    return result.freeze();
  }
}

AudioMetadataResult extractAudioMetadata(Map<String, Object?> request) {
  final fileName = request['fileName']! as String;
  final bytes = request['bytes']! as Uint8List;
  return AudioMetadataExtractor.extract(fileName, bytes);
}

class _MutableMetadata {
  String title = '';
  String titleSource = 'unknown';
  String? artist;
  String artistSource = 'unknown';
  String? album;
  String? genre;
  int? trackNumber;
  int? year;
  int? durationSeconds;
  String durationSource = 'unknown';
  int? bpm;
  String bpmSource = 'unknown';
  double? bpmConfidence;
  int? energy;
  String energySource = 'unknown';
  String? key;
  String keySource = 'unknown';
  Uint8List? coverImage;
  String analysisStatus = 'pending';

  void merge(_TagMetadata tags) {
    if (tags.title != null) {
      title = tags.title!;
      titleSource = 'embedded';
    }
    if (tags.artist != null) {
      artist = tags.artist;
      artistSource = 'embedded';
    }
    album = tags.album ?? album;
    genre = tags.genre ?? genre;
    trackNumber = tags.trackNumber ?? trackNumber;
    year = tags.year ?? year;
    if (tags.bpm != null && tags.bpm! >= 40 && tags.bpm! <= 240) {
      bpm = tags.bpm;
      bpmSource = 'embedded';
      bpmConfidence = 1;
    }
    if (tags.key != null) {
      key = tags.key;
      keySource = 'embedded';
    }
    coverImage = tags.coverImage ?? coverImage;
  }

  AudioMetadataResult freeze() => AudioMetadataResult(
    title: title,
    titleSource: titleSource,
    artist: artist,
    artistSource: artistSource,
    album: album,
    genre: genre,
    trackNumber: trackNumber,
    year: year,
    durationSeconds: durationSeconds,
    durationSource: durationSource,
    bpm: bpm,
    bpmSource: bpmSource,
    bpmConfidence: bpmConfidence,
    energy: energy,
    energySource: energySource,
    key: key,
    keySource: keySource,
    coverImage: coverImage,
    analysisStatus: analysisStatus,
  );
}

class _TagMetadata {
  String? title;
  String? artist;
  String? album;
  String? genre;
  int? trackNumber;
  int? year;
  int? bpm;
  String? key;
  Uint8List? coverImage;
}

String _fallbackTitle(String fileName) {
  final name = path
      .basenameWithoutExtension(fileName)
      .replaceAll(RegExp(r'[_-]+'), ' ')
      .trim();
  if (name.isEmpty) return 'Arquivo de áudio';
  return name;
}

_TagMetadata _readId3(Uint8List bytes) {
  final result = _TagMetadata();
  if (bytes.length >= 10 && _startsWithAscii(bytes, 0, 'ID3')) {
    final version = bytes[3];
    final tagEnd = 10 + _synchsafe(bytes, 6);
    if (tagEnd <= bytes.length && (version == 3 || version == 4)) {
      var offset = 10;
      while (offset + 10 <= tagEnd) {
        final frameId = ascii.decode(bytes.sublist(offset, offset + 4));
        if (frameId.trim().isEmpty || frameId.startsWith('\u0000')) break;
        final size = version == 4
            ? _synchsafe(bytes, offset + 4)
            : _uint32be(bytes, offset + 4);
        final start = offset + 10;
        final end = start + size;
        if (size <= 0 || end > tagEnd) break;
        final frame = bytes.sublist(start, end);
        switch (frameId) {
          case 'TIT2':
            result.title = _decodeId3Text(frame);
          case 'TPE1':
            result.artist = _decodeId3Text(frame);
          case 'TALB':
            result.album = _decodeId3Text(frame);
          case 'TCON':
            result.genre = _decodeId3Text(frame);
          case 'TRCK':
            result.trackNumber = int.tryParse(
              _decodeId3Text(frame)?.split('/').first ?? '',
            );
          case 'TDRC':
          case 'TYER':
            result.year = int.tryParse(
              RegExp(r'\d{4}')
                      .firstMatch(_decodeId3Text(frame) ?? '')
                      ?.group(0) ??
                  '',
            );
          case 'TBPM':
            final parsed = double.tryParse(_decodeId3Text(frame) ?? '');
            if (parsed != null) result.bpm = parsed.round();
          case 'TKEY':
            result.key = _toCamelotKey(_decodeId3Text(frame));
          case 'APIC':
            result.coverImage = _readId3Picture(frame);
        }
        offset = end;
      }
    }
  }

  if (bytes.length >= 128 &&
      _startsWithAscii(bytes, bytes.length - 128, 'TAG')) {
    final start = bytes.length - 128;
    result.title ??= _decodeLatin1Field(bytes, start + 3, 30);
    result.artist ??= _decodeLatin1Field(bytes, start + 33, 30);
    result.album ??= _decodeLatin1Field(bytes, start + 63, 30);
    result.year ??= int.tryParse(
      _decodeLatin1Field(bytes, start + 93, 4) ?? '',
    );
  }
  return result;
}

String? _decodeId3Text(Uint8List frame) {
  if (frame.isEmpty) return null;
  final encoding = frame[0];
  final bytes = frame.sublist(1);
  String value;
  switch (encoding) {
    case 0:
      value = latin1.decode(bytes, allowInvalid: true);
    case 1:
      final littleEndian =
          bytes.length >= 2 && bytes[0] == 0xff && bytes[1] == 0xfe;
      final start =
          bytes.length >= 2 &&
              ((bytes[0] == 0xff && bytes[1] == 0xfe) ||
                  (bytes[0] == 0xfe && bytes[1] == 0xff))
          ? 2
          : 0;
      value = _decodeUtf16(bytes, start, littleEndian);
    case 2:
      value = _decodeUtf16(bytes, 0, false);
    case 3:
      value = utf8.decode(bytes, allowMalformed: true);
    default:
      return null;
  }
  final clean = value.replaceAll('\u0000', '').trim();
  return clean.isEmpty ? null : clean;
}

String _decodeUtf16(Uint8List bytes, int start, bool littleEndian) {
  final units = <int>[];
  for (var index = start; index + 1 < bytes.length; index += 2) {
    units.add(
      littleEndian
          ? bytes[index] | (bytes[index + 1] << 8)
          : (bytes[index] << 8) | bytes[index + 1],
    );
  }
  return String.fromCharCodes(units);
}

Uint8List? _readId3Picture(Uint8List frame) {
  if (frame.length < 5) return null;
  final encoding = frame[0];
  var offset = 1;
  while (offset < frame.length && frame[offset] != 0) {
    offset++;
  }
  if (offset >= frame.length) return null;
  offset++;
  if (offset >= frame.length) return null;
  offset++;
  if (encoding == 1 || encoding == 2) {
    while (offset + 1 < frame.length &&
        !(frame[offset] == 0 && frame[offset + 1] == 0)) {
      offset += 2;
    }
    offset += 2;
  } else {
    while (offset < frame.length && frame[offset] != 0) {
      offset++;
    }
    offset++;
  }
  if (offset >= frame.length) return null;
  final image = Uint8List.fromList(frame.sublist(offset));
  return image.length <= 1024 * 1024 ? image : null;
}

class _WavData {
  const _WavData({
    required this.dataOffset,
    required this.dataLength,
    required this.channels,
    required this.sampleRate,
    required this.byteRate,
    required this.blockAlign,
    required this.bitsPerSample,
    required this.formatCode,
  });

  final int dataOffset;
  final int dataLength;
  final int channels;
  final int sampleRate;
  final int byteRate;
  final int blockAlign;
  final int bitsPerSample;
  final int formatCode;

  int? get durationSeconds =>
      byteRate > 0 ? (dataLength / byteRate).round() : null;
}

_WavData? _readWav(Uint8List bytes) {
  if (bytes.length < 44 ||
      !_startsWithAscii(bytes, 0, 'RIFF') ||
      !_startsWithAscii(bytes, 8, 'WAVE')) {
    return null;
  }

  final view = ByteData.sublistView(bytes);
  var offset = 12;
  int? formatCode;
  int? channels;
  int? sampleRate;
  int? byteRate;
  int? blockAlign;
  int? bitsPerSample;
  int? dataOffset;
  int? dataLength;

  while (offset + 8 <= bytes.length) {
    final chunkSize = view.getUint32(offset + 4, Endian.little);
    final chunkStart = offset + 8;
    final chunkEnd = chunkStart + chunkSize;
    if (chunkEnd > bytes.length) return null;
    if (_startsWithAscii(bytes, offset, 'fmt ') && chunkSize >= 16) {
      formatCode = view.getUint16(chunkStart, Endian.little);
      if (formatCode == 0xfffe && chunkSize >= 40) {
        formatCode = view.getUint16(chunkStart + 24, Endian.little);
      }
      channels = view.getUint16(chunkStart + 2, Endian.little);
      sampleRate = view.getUint32(chunkStart + 4, Endian.little);
      byteRate = view.getUint32(chunkStart + 8, Endian.little);
      blockAlign = view.getUint16(chunkStart + 12, Endian.little);
      bitsPerSample = view.getUint16(chunkStart + 14, Endian.little);
    } else if (_startsWithAscii(bytes, offset, 'data')) {
      dataOffset = chunkStart;
      dataLength = chunkSize;
    }
    offset = chunkEnd + (chunkSize.isOdd ? 1 : 0);
  }

  if (formatCode == null ||
      channels == null ||
      sampleRate == null ||
      byteRate == null ||
      blockAlign == null ||
      bitsPerSample == null ||
      dataOffset == null ||
      dataLength == null ||
      channels < 1 ||
      sampleRate < 1 ||
      byteRate < 1 ||
      blockAlign < 1 ||
      dataLength < blockAlign) {
    return null;
  }
  return _WavData(
    dataOffset: dataOffset,
    dataLength: dataLength,
    channels: channels,
    sampleRate: sampleRate,
    byteRate: byteRate,
    blockAlign: blockAlign,
    bitsPerSample: bitsPerSample,
    formatCode: formatCode,
  );
}

void _readWavInfo(Uint8List bytes, _WavData wav, _MutableMetadata result) {
  final view = ByteData.sublistView(bytes);
  var offset = 12;
  while (offset + 8 <= bytes.length) {
    final size = view.getUint32(offset + 4, Endian.little);
    final start = offset + 8;
    final end = start + size;
    if (end > bytes.length) return;
    if (_startsWithAscii(bytes, offset, 'LIST') &&
        size >= 4 &&
        _startsWithAscii(bytes, start, 'INFO')) {
      var item = start + 4;
      while (item + 8 <= end) {
        final itemSize = view.getUint32(item + 4, Endian.little);
        final valueStart = item + 8;
        final valueEnd = valueStart + itemSize;
        if (valueEnd > end) break;
        final value = latin1
            .decode(bytes.sublist(valueStart, valueEnd), allowInvalid: true)
            .replaceAll('\u0000', '')
            .trim();
        if (value.isNotEmpty) {
          if (_startsWithAscii(bytes, item, 'INAM')) {
            result.title = value;
            result.titleSource = 'embedded';
          } else if (_startsWithAscii(bytes, item, 'IART')) {
            result.artist = value;
            result.artistSource = 'embedded';
          } else if (_startsWithAscii(bytes, item, 'IPRD')) {
            result.album = value;
          } else if (_startsWithAscii(bytes, item, 'IGNR')) {
            result.genre = value;
          } else if (_startsWithAscii(bytes, item, 'ICRD')) {
            result.year = int.tryParse(
              RegExp(r'\d{4}').firstMatch(value)?.group(0) ?? '',
            );
          } else if (_startsWithAscii(bytes, item, 'ITRK')) {
            result.trackNumber = int.tryParse(value);
          }
        }
        item = valueEnd + (itemSize.isOdd ? 1 : 0);
      }
    } else if (_startsWithAscii(bytes, offset, 'id3 ')) {
      result.merge(_readId3(bytes.sublist(start, end)));
    }
    offset = end + (size.isOdd ? 1 : 0);
  }
}

class _PcmAnalysis {
  const _PcmAnalysis({
    this.bpm,
    this.bpmConfidence,
    this.energy,
    this.key,
  });

  final int? bpm;
  final double? bpmConfidence;
  final int? energy;
  final String? key;
}

_PcmAnalysis _analyzePcmWav(Uint8List bytes, _WavData wav) {
  if (wav.formatCode != 1 && wav.formatCode != 3) {
    return const _PcmAnalysis();
  }
  if (!const {8, 16, 24, 32}.contains(wav.bitsPerSample) ||
      (wav.formatCode == 3 && wav.bitsPerSample != 32)) {
    return const _PcmAnalysis();
  }

  final bytesPerSample = wav.bitsPerSample ~/ 8;
  if (wav.blockAlign < bytesPerSample * wav.channels) {
    return const _PcmAnalysis();
  }
  final totalFrames = wav.dataLength ~/ wav.blockAlign;
  final samplesPerEnvelopeFrame = math.max(1, wav.sampleRate ~/ 100);
  final envelope = <double>[];
  var squareSum = 0.0;
  var sampleCount = 0;
  final view = ByteData.sublistView(bytes);
  for (var frame = 0; frame < totalFrames; frame += samplesPerEnvelopeFrame) {
    final frameEnd = math.min(totalFrames, frame + samplesPerEnvelopeFrame);
    var frameSquareSum = 0.0;
    var frameSampleCount = 0;
    for (var sampleFrame = frame; sampleFrame < frameEnd; sampleFrame++) {
      final frameStart = wav.dataOffset + sampleFrame * wav.blockAlign;
      for (var channel = 0; channel < wav.channels; channel++) {
        final sample = _readPcmSample(
          view,
          frameStart + channel * bytesPerSample,
          wav.bitsPerSample,
          wav.formatCode,
        );
        if (sample == null) return const _PcmAnalysis();
        frameSquareSum += sample * sample;
        squareSum += sample * sample;
        frameSampleCount++;
        sampleCount++;
      }
    }
    if (frameSampleCount > 0) {
      envelope.add(math.sqrt(frameSquareSum / frameSampleCount));
    }
  }

  final rms = sampleCount == 0 ? 0.0 : math.sqrt(squareSum / sampleCount);
  final energy = _energyFromSignal(rms, envelope);
  final bpmEstimate = _estimateBpm(envelope);
  final key = _estimateKey(view, wav, totalFrames, bytesPerSample);
  return _PcmAnalysis(
    bpm: bpmEstimate.$1,
    bpmConfidence: bpmEstimate.$2,
    energy: energy,
    key: key,
  );
}

double? _readPcmSample(
  ByteData bytes,
  int offset,
  int bitsPerSample,
  int formatCode,
) {
  if (formatCode == 3) {
    final value = bytes.getFloat32(offset, Endian.little);
    return value.isFinite ? value.clamp(-1.0, 1.0) : null;
  }
  return switch (bitsPerSample) {
    8 => (bytes.getUint8(offset) - 128) / 128,
    16 => bytes.getInt16(offset, Endian.little) / 32768,
    24 => _readInt24(bytes, offset) / 8388608,
    32 => bytes.getInt32(offset, Endian.little) / 2147483648,
    _ => null,
  };
}

int _readInt24(ByteData bytes, int offset) {
  var value =
      bytes.getUint8(offset) |
      (bytes.getUint8(offset + 1) << 8) |
      (bytes.getUint8(offset + 2) << 16);
  if ((value & 0x800000) != 0) value |= 0xff000000;
  return value;
}

int? _energyFromSignal(double rms, List<double> envelope) {
  if (rms <= 0 || !rms.isFinite) return null;
  final dbfs = 20 * (math.log(rms) / math.ln10);
  if (dbfs < -60) return null;
  final baseEnergy = ((dbfs + 50).clamp(0.0, 45.0) / 45.0) * 8.0 + 1.0;

  var dynamicBoost = 0.0;
  if (envelope.length > 1) {
    var diffSum = 0.0;
    for (var i = 1; i < envelope.length; i++) {
      diffSum += (envelope[i] - envelope[i - 1]).abs();
    }
    final meanFlux = diffSum / (envelope.length - 1);
    dynamicBoost = (meanFlux / math.max(rms, 0.01)).clamp(0.0, 1.0);
  }
  return (baseEnergy + dynamicBoost).round().clamp(1, 10);
}

(int?, double?) _estimateBpm(List<double> rmsEnvelope) {
  if (rmsEnvelope.length < 300) return (null, null);
  final onset = List<double>.filled(rmsEnvelope.length, 0);
  var onsetPeak = 0.0;
  for (var index = 1; index < rmsEnvelope.length; index++) {
    final value = math
        .max(0.0, rmsEnvelope[index] - rmsEnvelope[index - 1])
        .toDouble();
    onset[index] = value;
    onsetPeak = math.max(onsetPeak, value);
  }
  if (onsetPeak < 0.002) return (null, null);

  final minLag = (6000 / 240).round();
  final maxLag = (6000 / 40).round();
  final scores = <int, double>{};
  var bestLag = 0;
  var bestScore = 0.0;
  for (var lag = minLag; lag <= maxLag; lag++) {
    var correlation = 0.0;
    var pairs = 0;
    for (var index = lag; index < onset.length; index++) {
      correlation += onset[index] * onset[index - lag];
      pairs++;
    }
    if (pairs == 0) continue;
    final score = correlation / pairs * math.pow(1 / lag, 0.25).toDouble();
    scores[lag] = score;
    if (score > bestScore) {
      bestScore = score;
      bestLag = lag;
    }
  }
  if (bestLag == 0 || bestScore <= 0) return (null, null);

  // Resolve half-time / double-time octave ambiguity toward typical DJ tempo (80..165 BPM).
  final initialBpm = 6000 / bestLag;
  if (initialBpm < 80) {
    final halfLag = (bestLag / 2).round();
    final halfScore = _peakAround(scores, halfLag, radius: 1);
    if (halfScore != null && halfScore.$2 >= bestScore * 0.72) {
      bestLag = halfScore.$1;
      bestScore = halfScore.$2;
    }
  } else if (initialBpm > 165) {
    final doubleLag = bestLag * 2;
    final doubleScore = _peakAround(scores, doubleLag, radius: 2);
    if (doubleScore != null && doubleScore.$2 >= bestScore * 0.72) {
      bestLag = doubleScore.$1;
      bestScore = doubleScore.$2;
    }
  }

  var secondScore = 0.0;
  for (final entry in scores.entries) {
    final lag = entry.key;
    final isSameOrOctave =
        (lag - bestLag).abs() <= 2 ||
        (lag - bestLag * 2).abs() <= 3 ||
        (lag * 2 - bestLag).abs() <= 3;
    if (!isSameOrOctave && entry.value > secondScore) {
      secondScore = entry.value;
    }
  }

  final confidence = (bestScore / (bestScore + secondScore))
      .clamp(0.0, 1.0)
      .toDouble();
  if (confidence < 0.35) return (null, confidence);
  return ((6000 / bestLag).round().clamp(40, 240), confidence);
}

(int, double)? _peakAround(Map<int, double> scores, int center, {int radius = 1}) {
  int? bestLag;
  var bestScore = 0.0;
  for (var lag = center - radius; lag <= center + radius; lag++) {
    final score = scores[lag];
    if (score != null && score > bestScore) {
      bestScore = score;
      bestLag = lag;
    }
  }
  return bestLag == null ? null : (bestLag, bestScore);
}

String? _estimateKey(
  ByteData view,
  _WavData wav,
  int totalFrames,
  int bytesPerSample,
) {
  const fftSize = 4096;
  final stride = math.max(1, wav.sampleRate ~/ 11025);
  final effectiveRate = wav.sampleRate / stride;
  final neededSourceFrames = fftSize * stride;
  if (totalFrames < neededSourceFrames) return null;

  final maxWindows = 20;
  final availableStartFrames = totalFrames - neededSourceFrames;
  final windowCount = math.min(
    maxWindows,
    math.max(1, totalFrames ~/ neededSourceFrames),
  );
  final step = windowCount == 1 ? 0 : availableStartFrames ~/ (windowCount - 1);

  final chroma = List<double>.filled(12, 0.0);
  final real = Float64List(fftSize);
  final imag = Float64List(fftSize);
  final hann = Float64List(fftSize);
  for (var i = 0; i < fftSize; i++) {
    hann[i] = 0.5 * (1.0 - math.cos((2.0 * math.pi * i) / (fftSize - 1)));
  }

  var activeWindows = 0;
  for (var w = 0; w < windowCount; w++) {
    final startFrame = w * step;
    var energySum = 0.0;
    for (var i = 0; i < fftSize; i++) {
      final frameOffset =
          wav.dataOffset + (startFrame + i * stride) * wav.blockAlign;
      var mono = 0.0;
      for (var ch = 0; ch < wav.channels; ch++) {
        final s = _readPcmSample(
          view,
          frameOffset + ch * bytesPerSample,
          wav.bitsPerSample,
          wav.formatCode,
        );
        if (s == null) return null;
        mono += s;
      }
      mono /= wav.channels;
      energySum += mono * mono;
      real[i] = mono * hann[i];
      imag[i] = 0.0;
    }
    if (energySum / fftSize < 1e-6) continue;
    activeWindows++;
    _fftInPlace(real, imag);

    final half = fftSize ~/ 2;
    for (var bin = 1; bin < half; bin++) {
      final freq = bin * effectiveRate / fftSize;
      if (freq < 65.0 || freq > 2000.0) continue;
      final magSq = real[bin] * real[bin] + imag[bin] * imag[bin];
      if (magSq <= 0) continue;
      final midi = 69.0 + 12.0 * (math.log(freq / 440.0) / math.ln2);
      final pc = ((midi.round() % 12) + 12) % 12;
      chroma[pc] += math.sqrt(magSq);
    }
  }

  if (activeWindows == 0) return null;
  final totalChroma = chroma.fold<double>(0.0, (a, b) => a + b);
  if (totalChroma <= 0) return null;

  // Krumhansl-Schmuckler key profiles (C=0 .. B=11)
  const majorProfile = [
    6.35, 2.23, 3.48, 2.33, 4.38, 4.09,
    2.52, 5.19, 2.39, 3.66, 2.29, 2.88,
  ];
  const minorProfile = [
    6.33, 2.68, 3.52, 5.38, 2.60, 3.53,
    2.54, 4.75, 3.98, 2.69, 3.34, 3.17,
  ];
  const majorCamelot = [
    '8B', '3B', '10B', '5B', '12B', '7B',
    '2B', '9B', '4B', '11B', '6B', '1B',
  ];
  const minorCamelot = [
    '5A', '12A', '7A', '2A', '9A', '4A',
    '11A', '6A', '1A', '8A', '3A', '10A',
  ];

  var bestCorr = -1.0;
  String? bestKey;
  for (var tonic = 0; tonic < 12; tonic++) {
    final rotated = [
      for (var i = 0; i < 12; i++) chroma[(tonic + i) % 12],
    ];
    final majorCorr = _pearsonCorrelation(rotated, majorProfile);
    if (majorCorr > bestCorr) {
      bestCorr = majorCorr;
      bestKey = majorCamelot[tonic];
    }
    final minorCorr = _pearsonCorrelation(rotated, minorProfile);
    if (minorCorr > bestCorr) {
      bestCorr = minorCorr;
      bestKey = minorCamelot[tonic];
    }
  }

  // Require clear tonal correlation so pure percussion/noise is never labeled with a fake key.
  if (bestCorr < 0.55) return null;
  return bestKey;
}

double _pearsonCorrelation(List<double> x, List<double> y) {
  final n = x.length;
  var sumX = 0.0;
  var sumY = 0.0;
  for (var i = 0; i < n; i++) {
    sumX += x[i];
    sumY += y[i];
  }
  final meanX = sumX / n;
  final meanY = sumY / n;
  var num = 0.0;
  var denX = 0.0;
  var denY = 0.0;
  for (var i = 0; i < n; i++) {
    final dx = x[i] - meanX;
    final dy = y[i] - meanY;
    num += dx * dy;
    denX += dx * dx;
    denY += dy * dy;
  }
  final den = math.sqrt(denX * denY);
  return den == 0 ? 0.0 : num / den;
}

void _fftInPlace(Float64List real, Float64List imag) {
  final n = real.length;
  var j = 0;
  for (var i = 1; i < n; i++) {
    var bit = n >> 1;
    while ((j & bit) != 0) {
      j ^= bit;
      bit >>= 1;
    }
    j ^= bit;
    if (i < j) {
      final tr = real[i];
      real[i] = real[j];
      real[j] = tr;
      final ti = imag[i];
      imag[i] = imag[j];
      imag[j] = ti;
    }
  }
  for (var len = 2; len <= n; len <<= 1) {
    final half = len >> 1;
    final angle = -2.0 * math.pi / len;
    final wLenRe = math.cos(angle);
    final wLenIm = math.sin(angle);
    for (var i = 0; i < n; i += len) {
      var wRe = 1.0;
      var wIm = 0.0;
      for (var k = 0; k < half; k++) {
        final even = i + k;
        final odd = even + half;
        final tRe = wRe * real[odd] - wIm * imag[odd];
        final tIm = wRe * imag[odd] + wIm * real[odd];
        real[odd] = real[even] - tRe;
        imag[odd] = imag[even] - tIm;
        real[even] += tRe;
        imag[even] += tIm;
        final nextRe = wRe * wLenRe - wIm * wLenIm;
        wIm = wRe * wLenIm + wIm * wLenRe;
        wRe = nextRe;
      }
    }
  }
}

class _FrameMetadata {
  const _FrameMetadata({required this.durationSeconds, required this.frames});

  final int durationSeconds;
  final int frames;
}

_FrameMetadata? _readMp3Frames(Uint8List bytes) {
  var offset = 0;
  if (bytes.length >= 10 && _startsWithAscii(bytes, 0, 'ID3')) {
    offset = 10 + _synchsafe(bytes, 6);
    if (offset > bytes.length) return null;
  }
  var frameCount = 0;
  var sampleCount = 0;
  var sampleRate = 0;
  while (offset + 4 <= bytes.length) {
    final frame = _mp3FrameAt(bytes, offset);
    if (frame == null) {
      if (frameCount == 0) {
        offset++;
        continue;
      }
      break;
    }
    if (offset + frame.length > bytes.length) break;
    frameCount++;
    sampleCount += frame.samples;
    sampleRate = frame.sampleRate;
    offset += frame.length;
  }
  if (frameCount == 0 || sampleRate == 0) return null;
  return _FrameMetadata(
    durationSeconds: (sampleCount / sampleRate).round(),
    frames: frameCount,
  );
}

class _Mp3Frame {
  const _Mp3Frame(this.length, this.sampleRate, this.samples);

  final int length;
  final int sampleRate;
  final int samples;
}

_Mp3Frame? _mp3FrameAt(Uint8List bytes, int offset) {
  if (offset + 4 > bytes.length ||
      bytes[offset] != 0xff ||
      (bytes[offset + 1] & 0xe0) != 0xe0) {
    return null;
  }
  final version = (bytes[offset + 1] >> 3) & 0x03;
  final layer = (bytes[offset + 1] >> 1) & 0x03;
  final bitrateIndex = (bytes[offset + 2] >> 4) & 0x0f;
  final sampleRateIndex = (bytes[offset + 2] >> 2) & 0x03;
  if (version == 1 ||
      layer != 1 ||
      bitrateIndex == 0 ||
      bitrateIndex == 15 ||
      sampleRateIndex == 3) {
    return null;
  }

  const mpeg1Layer3 = [
    0,
    32,
    40,
    48,
    56,
    64,
    80,
    96,
    112,
    128,
    160,
    192,
    224,
    256,
    320,
    0,
  ];
  const mpeg2Layer3 = [
    0,
    8,
    16,
    24,
    32,
    40,
    48,
    56,
    64,
    80,
    96,
    112,
    128,
    144,
    160,
    0,
  ];
  const sampleRates = [44100, 48000, 32000];
  final mpeg1 = version == 3;
  final bitrate = (mpeg1 ? mpeg1Layer3 : mpeg2Layer3)[bitrateIndex] * 1000;
  final divisor = version == 3
      ? 1
      : version == 2
      ? 2
      : 4;
  final rate = sampleRates[sampleRateIndex] ~/ divisor;
  final padding = (bytes[offset + 2] >> 1) & 1;
  final length = ((mpeg1 ? 144 : 72) * bitrate ~/ rate) + padding;
  if (length < 4) return null;
  return _Mp3Frame(length, rate, mpeg1 ? 1152 : 576);
}

_FrameMetadata? _readAacFrames(Uint8List bytes) {
  var offset = 0;
  if (bytes.length >= 10 && _startsWithAscii(bytes, 0, 'ID3')) {
    offset = 10 + _synchsafe(bytes, 6);
    if (offset > bytes.length) return null;
  }
  const sampleRates = [
    96000,
    88200,
    64000,
    48000,
    44100,
    32000,
    24000,
    22050,
    16000,
    12000,
    11025,
    8000,
    7350,
  ];
  var frameCount = 0;
  var samples = 0;
  var sampleRate = 0;
  while (offset + 7 <= bytes.length) {
    if (bytes[offset] != 0xff || (bytes[offset + 1] & 0xf6) != 0xf0) {
      if (frameCount == 0) {
        offset++;
        continue;
      }
      break;
    }
    final rateIndex = (bytes[offset + 2] >> 2) & 0x0f;
    if (rateIndex >= sampleRates.length) return null;
    final frameLength =
        ((bytes[offset + 3] & 0x03) << 11) |
        (bytes[offset + 4] << 3) |
        (bytes[offset + 5] >> 5);
    if (frameLength < 7 || offset + frameLength > bytes.length) break;
    sampleRate = sampleRates[rateIndex];
    samples += 1024 * ((bytes[offset + 6] & 0x03) + 1);
    frameCount++;
    offset += frameLength;
  }
  if (frameCount == 0 || sampleRate == 0) return null;
  return _FrameMetadata(
    durationSeconds: (samples / sampleRate).round(),
    frames: frameCount,
  );
}

bool _hasMp4FileType(Uint8List bytes) {
  var offset = 0;
  while (offset + 8 <= bytes.length && offset < 1024) {
    final size = _uint32be(bytes, offset);
    if (size < 8 || offset + size > bytes.length) return false;
    if (_startsWithAscii(bytes, offset + 4, 'ftyp')) return true;
    offset += size;
  }
  return false;
}

class _Mp4Metadata {
  const _Mp4Metadata(this.durationSeconds, this.metadata);

  final int? durationSeconds;
  final _TagMetadata metadata;
}

_Mp4Metadata _readMp4Metadata(Uint8List bytes) {
  final metadata = _TagMetadata();
  int? durationSeconds;
  void visit(int start, int end, {String? itemType, bool skipFullBox = false}) {
    var offset = start + (skipFullBox ? 4 : 0);
    while (offset + 8 <= end) {
      final headerSize = _uint32be(bytes, offset);
      final type = latin1.decode(bytes.sublist(offset + 4, offset + 8));
      var boxSize = headerSize;
      var boxStart = offset + 8;
      if (headerSize == 1 && offset + 16 <= end) {
        final high = _uint32be(bytes, offset + 8);
        final low = _uint32be(bytes, offset + 12);
        boxSize = high * 0x100000000 + low;
        boxStart = offset + 16;
      } else if (headerSize == 0) {
        boxSize = end - offset;
      }
      if (boxSize < boxStart - offset || offset + boxSize > end) break;
      final boxEnd = offset + boxSize;
      if (type == 'mvhd') {
        final view = ByteData.sublistView(bytes);
        final version = bytes[boxStart];
        if (version == 1 && boxSize >= boxStart - offset + 32) {
          final timescale = view.getUint32(boxStart + 20, Endian.big);
          final duration = view.getUint64(boxStart + 24, Endian.big);
          if (timescale > 0) durationSeconds = (duration / timescale).round();
        } else if (version == 0 && boxSize >= boxStart - offset + 20) {
          final timescale = view.getUint32(boxStart + 12, Endian.big);
          final duration = view.getUint32(boxStart + 16, Endian.big);
          if (timescale > 0) durationSeconds = (duration / timescale).round();
        }
      } else if (type == 'data' && itemType != null && boxSize >= 16) {
        final valueStart = boxStart + 8;
        final valueEnd = boxEnd;
        if (itemType == 'trkn' && valueEnd - valueStart >= 4) {
          metadata.trackNumber = _uint16be(bytes, valueStart + 2);
        } else if (itemType == 'tmpo' && valueEnd - valueStart >= 2) {
          metadata.bpm = _uint16be(bytes, valueStart);
        } else if (itemType == 'covr') {
          final image = Uint8List.fromList(bytes.sublist(valueStart, valueEnd));
          if (image.length <= 1024 * 1024) metadata.coverImage = image;
        } else {
          final value = utf8
              .decode(bytes.sublist(valueStart, valueEnd), allowMalformed: true)
              .replaceAll('\u0000', '')
              .trim();
          if (value.isNotEmpty) {
            switch (itemType) {
              case '\u00a9nam':
                metadata.title = value;
              case '\u00a9ART':
                metadata.artist = value;
              case '\u00a9alb':
                metadata.album = value;
              case '\u00a9gen':
                metadata.genre = value;
              case '\u00a9day':
                metadata.year = int.tryParse(
                  RegExp(r'\d{4}').firstMatch(value)?.group(0) ?? '',
                );
            }
          }
        }
      } else if (const {
        'moov',
        'trak',
        'mdia',
        'minf',
        'stbl',
        'udta',
        'ilst',
      }.contains(type)) {
        visit(boxStart, boxEnd, itemType: type == 'ilst' ? null : itemType);
      } else if (type == 'meta') {
        visit(boxStart, boxEnd, skipFullBox: true);
      } else if (itemType == null &&
          _startsWithAscii(bytes, offset + 4, '\u00a9')) {
        visit(boxStart, boxEnd, itemType: type);
      }
      offset = boxEnd;
    }
  }

  visit(0, bytes.length);
  return _Mp4Metadata(durationSeconds, metadata);
}

class _FlacMetadata {
  const _FlacMetadata(this.durationSeconds, this.metadata);

  final int? durationSeconds;
  final _TagMetadata metadata;
}

_FlacMetadata _readFlacMetadata(Uint8List bytes) {
  final metadata = _TagMetadata();
  var offset = 4;
  int? sampleRate;
  int? sampleCount;
  while (offset + 4 <= bytes.length) {
    final first = bytes[offset];
    final type = first & 0x7f;
    final size =
        (bytes[offset + 1] << 16) |
        (bytes[offset + 2] << 8) |
        bytes[offset + 3];
    final start = offset + 4;
    final end = start + size;
    if (end > bytes.length) break;
    if (type == 0 && size >= 18) {
      sampleRate =
          (bytes[start + 10] << 12) |
          (bytes[start + 11] << 4) |
          (bytes[start + 12] >> 4);
      sampleCount =
          ((bytes[start + 13] & 0x0f) << 32) |
          (bytes[start + 14] << 24) |
          (bytes[start + 15] << 16) |
          (bytes[start + 16] << 8) |
          bytes[start + 17];
    } else if (type == 4 && size >= 8) {
      _readVorbisComments(bytes, start, end, metadata);
    } else if (type == 6) {
      metadata.coverImage ??= _readFlacPicture(bytes, start, end);
    }
    offset = end;
    if ((first & 0x80) != 0) break;
  }
  final duration =
      sampleRate != null &&
          sampleRate > 0 &&
          sampleCount != null &&
          sampleCount > 0
      ? (sampleCount / sampleRate).round()
      : null;
  return _FlacMetadata(duration, metadata);
}

_TagMetadata _readOggTags(Uint8List bytes) {
  final metadata = _TagMetadata();
  var commentOffset = -1;
  for (final marker in const ['\u0003vorbis', 'OpusTags']) {
    final markerBytes = ascii.encode(marker);
    for (var offset = 0; offset + markerBytes.length < bytes.length; offset++) {
      if (_matches(bytes, offset, markerBytes)) {
        commentOffset = offset + markerBytes.length;
        break;
      }
    }
    if (commentOffset >= 0) break;
  }
  if (commentOffset >= 0) {
    _readVorbisComments(bytes, commentOffset, bytes.length, metadata);
  }
  return metadata;
}

_OggMetadata _readOggMetadata(Uint8List bytes) {
  final metadata = _readOggTags(bytes);
  int? sampleRate;
  var maxGranule = 0;
  for (var offset = 0; offset + 27 <= bytes.length; offset++) {
    if (!_startsWithAscii(bytes, offset, 'OggS')) continue;
    final view = ByteData.sublistView(bytes);
    final granuleLow = view.getUint32(offset + 6, Endian.little);
    final granuleHigh = view.getUint32(offset + 10, Endian.little);
    final granule = granuleHigh * 0x100000000 + granuleLow;
    if (granule > maxGranule) maxGranule = granule;
  }
  for (var offset = 0; offset + 16 <= bytes.length; offset++) {
    if (_startsWithAscii(bytes, offset, '\u0001vorbis')) {
      sampleRate = ByteData.sublistView(bytes)
          .getUint32(offset + 12, Endian.little);
      break;
    }
  }
  final duration = sampleRate != null && sampleRate > 0 && maxGranule > 0
      ? (maxGranule / sampleRate).round()
      : null;
  return _OggMetadata(duration, metadata);
}

class _OggMetadata {
  const _OggMetadata(this.durationSeconds, this.metadata);

  final int? durationSeconds;
  final _TagMetadata metadata;
}

void _readVorbisComments(
  Uint8List bytes,
  int offset,
  int end,
  _TagMetadata metadata,
) {
  if (offset + 4 > end) return;
  var cursor = offset;
  final vendorLength = _uint32le(bytes, cursor);
  cursor += 4 + vendorLength;
  if (cursor + 4 > end) return;
  final count = _uint32le(bytes, cursor);
  cursor += 4;
  for (var index = 0; index < count && cursor + 4 <= end; index++) {
    final length = _uint32le(bytes, cursor);
    cursor += 4;
    if (length <= 0 || cursor + length > end) return;
    final comment = utf8.decode(
      bytes.sublist(cursor, cursor + length),
      allowMalformed: true,
    );
    cursor += length;
    final separator = comment.indexOf('=');
    if (separator <= 0) continue;
    final key = comment.substring(0, separator).toUpperCase();
    final value = comment.substring(separator + 1).trim();
    if (value.isEmpty) continue;
    switch (key) {
      case 'TITLE':
        metadata.title = value;
      case 'ARTIST':
        metadata.artist = value;
      case 'ALBUM':
        metadata.album = value;
      case 'GENRE':
        metadata.genre = value;
      case 'TRACKNUMBER':
        metadata.trackNumber = int.tryParse(value.split('/').first);
      case 'DATE':
      case 'YEAR':
        metadata.year = int.tryParse(
          RegExp(r'\d{4}').firstMatch(value)?.group(0) ?? '',
        );
      case 'BPM':
      case 'TEMPO':
        final bpm = double.tryParse(value);
        if (bpm != null) metadata.bpm = bpm.round();
      case 'INITIALKEY':
        metadata.key = _toCamelotKey(value);
    }
  }
}

Uint8List? _readFlacPicture(Uint8List bytes, int start, int end) {
  if (start + 32 > end) return null;
  var cursor = start + 4;
  final mimeLength = _uint32be(bytes, cursor);
  cursor += 4 + mimeLength;
  if (cursor + 4 > end) return null;
  final descriptionLength = _uint32be(bytes, cursor);
  cursor += 4 + descriptionLength;
  if (cursor + 20 > end) return null;
  cursor += 16;
  final imageLength = _uint32be(bytes, cursor);
  cursor += 4;
  if (imageLength <= 0 ||
      cursor + imageLength > end ||
      imageLength > 1024 * 1024) {
    return null;
  }
  return Uint8List.fromList(bytes.sublist(cursor, cursor + imageLength));
}

String? _toCamelotKey(String? source) {
  if (source == null) return null;
  final value = source.trim().toLowerCase().replaceAll(' ', '');
  if (RegExp(r'^(?:[1-9]|1[0-2])[ab]$', caseSensitive: false).hasMatch(value)) {
    return value.toUpperCase();
  }
  const keys = {
    'c': '8B',
    'am': '8A',
    'g': '9B',
    'em': '9A',
    'd': '10B',
    'bm': '10A',
    'a': '11B',
    'f#m': '11A',
    'e': '12B',
    'c#m': '12A',
    'b': '1B',
    'g#m': '1A',
    'f#': '2B',
    'd#m': '2A',
    'c#': '3B',
    'a#m': '3A',
    'g#': '4B',
    'fm': '4A',
    'd#': '5B',
    'cm': '5A',
    'a#': '6B',
    'gm': '6A',
    'f': '7B',
    'dm': '7A',
    'bb': '8B',
    'gmin': '6A',
    'dmin': '7A',
    'cmin': '5A',
    'fmin': '4A',
    'amin': '8A',
    'emin': '9A',
    'bmin': '10A',
    'f#min': '11A',
    'c#min': '12A',
    'g#min': '1A',
    'd#min': '2A',
    'a#min': '3A',
  };
  return keys[value];
}

String? _decodeLatin1Field(Uint8List bytes, int start, int length) {
  final value = latin1
      .decode(bytes.sublist(start, start + length), allowInvalid: true)
      .replaceAll('\u0000', '')
      .trim();
  return value.isEmpty ? null : value;
}

int _synchsafe(Uint8List bytes, int offset) =>
    (bytes[offset] << 21) |
    (bytes[offset + 1] << 14) |
    (bytes[offset + 2] << 7) |
    bytes[offset + 3];

int _uint16be(Uint8List bytes, int offset) =>
    (bytes[offset] << 8) | bytes[offset + 1];

int _uint32be(Uint8List bytes, int offset) =>
    (bytes[offset] << 24) |
    (bytes[offset + 1] << 16) |
    (bytes[offset + 2] << 8) |
    bytes[offset + 3];

int _uint32le(Uint8List bytes, int offset) =>
    bytes[offset] |
    (bytes[offset + 1] << 8) |
    (bytes[offset + 2] << 16) |
    (bytes[offset + 3] << 24);

bool _startsWithAscii(Uint8List bytes, int offset, String value) {
  if (offset < 0 || offset + value.length > bytes.length) return false;
  for (var index = 0; index < value.length; index++) {
    if (bytes[offset + index] != value.codeUnitAt(index)) return false;
  }
  return true;
}

bool _matches(Uint8List bytes, int offset, List<int> value) {
  if (offset < 0 || offset + value.length > bytes.length) return false;
  for (var index = 0; index < value.length; index++) {
    if (bytes[offset + index] != value[index]) return false;
  }
  return true;
}
