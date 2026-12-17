import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixgo/services/audio_metadata_extractor.dart';

import 'support/audio_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('estimates BPM and energy from actual pulse audio in a WAV', () {
    final bytes = makePulsedWav();

    AudioMetadataExtractor.validate('pulse.wav', bytes);
    final metadata = AudioMetadataExtractor.extract('pulse.wav', bytes);

    expect(metadata.title, 'Generated Rhythm');
    expect(metadata.titleSource, 'embedded');
    expect(metadata.artist, 'Test Artist');
    expect(metadata.durationSeconds, 8);
    expect(metadata.bpm, closeTo(120, 3));
    expect(metadata.bpmSource, 'estimated');
    expect(metadata.bpmConfidence, greaterThanOrEqualTo(0.35));
    expect(metadata.energy, inInclusiveRange(1, 10));
    expect(metadata.energySource, 'estimated');
    expect(metadata.analysisStatus, 'completed');
  });

  test('estimates different BPMs and distinguishes louder vs quieter energy', () {
    final fast = AudioMetadataExtractor.extract(
      'fast.wav',
      makePulsedWav(bpm: 132, amplitude: 28000, title: null, artist: null),
    );
    final slow = AudioMetadataExtractor.extract(
      'slow.wav',
      makePulsedWav(bpm: 92, amplitude: 4000, title: null, artist: null),
    );

    expect(fast.bpm, closeTo(132, 3));
    expect(slow.bpm, closeTo(92, 3));
    expect(fast.energy, greaterThan(slow.energy!));
  });

  test('estimates musical key via FFT chromagram on tonal WAV audio', () {
    // C major triad (C4, E4, G4) -> Camelot 8B
    final cMajor = AudioMetadataExtractor.extract(
      'c_major.wav',
      makeTonalWav(frequenciesHz: const [261.63, 329.63, 392.00]),
    );
    // A minor triad (A3, C4, E4) -> Camelot 8A
    final aMinor = AudioMetadataExtractor.extract(
      'a_minor.wav',
      makeTonalWav(frequenciesHz: const [220.00, 261.63, 329.63]),
    );

    expect(cMajor.key, '8B');
    expect(cMajor.keySource, 'estimated');
    expect(aMinor.key, '8A');
    expect(aMinor.keySource, 'estimated');
  });

  test('does not invent BPM, energy, or key for silent PCM', () {
    final metadata = AudioMetadataExtractor.extract(
      'silence.wav',
      makePulsedWav(silent: true, title: null, artist: null),
    );

    expect(metadata.bpm, isNull);
    expect(metadata.energy, isNull);
    expect(metadata.key, isNull);
    expect(metadata.keySource, 'unknown');
    expect(metadata.durationSeconds, 8);
    expect(metadata.title, 'silence');
    expect(metadata.titleSource, 'filename');
    expect(metadata.artist, isNull);
  });

  test(
    'reads duration from a bundled MP3 without treating defaults as tags',
    () async {
      final data = await rootBundle.load('assets/audio/acid_rain.mp3');
      final bytes = Uint8List.fromList(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );

      AudioMetadataExtractor.validate('acid_rain.mp3', bytes);
      final metadata = AudioMetadataExtractor.extract('acid_rain.mp3', bytes);

      expect(metadata.durationSeconds, greaterThan(0));
      expect(metadata.title, 'acid rain');
      expect(metadata.titleSource, 'filename');
      expect(metadata.artist, isNull);
      expect(metadata.bpm, isNull);
      expect(metadata.energy, isNull);
      expect(metadata.analysisStatus, 'unsupported');
    },
  );

  test('extracts full ID3v2 metadata tags from an MP3 file', () async {
    final data = await rootBundle.load('assets/audio/acid_rain.mp3');
    final mp3Audio = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final taggedMp3 = _prependId3v23(
      mp3Audio: mp3Audio,
      frames: {
        'TIT2': 'Night Horizon',
        'TPE1': 'DJ Teste',
        'TALB': 'Club Sessions',
        'TCON': 'Techno',
        'TRCK': '3/10',
        'TDRC': '2025',
        'TBPM': '128',
        'TKEY': 'Am',
      },
    );

    final metadata = AudioMetadataExtractor.extract('track.mp3', taggedMp3);

    expect(metadata.title, 'Night Horizon');
    expect(metadata.titleSource, 'embedded');
    expect(metadata.artist, 'DJ Teste');
    expect(metadata.artistSource, 'embedded');
    expect(metadata.album, 'Club Sessions');
    expect(metadata.genre, 'Techno');
    expect(metadata.trackNumber, 3);
    expect(metadata.year, 2025);
    expect(metadata.bpm, 128);
    expect(metadata.bpmSource, 'embedded');
    expect(metadata.key, '8A');
    expect(metadata.keySource, 'embedded');
    expect(metadata.durationSeconds, greaterThan(0));
  });

  test('rejects extension mismatches and invalid container data', () {
    expect(
      () => AudioMetadataExtractor.validate('not-audio.mp3', Uint8List(24)),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => AudioMetadataExtractor.validate('corrupt.wav', Uint8List(48)),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => AudioMetadataExtractor.validate(
        'notes.txt',
        Uint8List.fromList([1, 2, 3]),
      ),
      throwsA(isA<FormatException>()),
    );
  });
}

Uint8List _prependId3v23({
  required Uint8List mp3Audio,
  required Map<String, String> frames,
}) {
  final body = BytesBuilder(copy: false);
  for (final entry in frames.entries) {
    final payload = [0, ...latin1.encode(entry.value)];
    body
      ..add(ascii.encode(entry.key))
      ..add([
        (payload.length >> 24) & 0xff,
        (payload.length >> 16) & 0xff,
        (payload.length >> 8) & 0xff,
        payload.length & 0xff,
      ])
      ..add([0, 0])
      ..add(payload);
  }
  final tagBytes = body.takeBytes();
  final size = tagBytes.length;
  final header = [
    ...ascii.encode('ID3'),
    3,
    0,
    0,
    (size >> 21) & 0x7f,
    (size >> 14) & 0x7f,
    (size >> 7) & 0x7f,
    size & 0x7f,
  ];
  return Uint8List.fromList([...header, ...tagBytes, ...mp3Audio]);
}
