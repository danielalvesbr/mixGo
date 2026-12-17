import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixgo/repositories/song_repository.dart';
import 'package:mixgo/services/deck_audio_engine.dart';
import 'package:mixgo/sql_helper.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/audio_fixtures.dart';

class _CapturingPlayer implements DeckAudioPlayer {
  Source? source;

  @override
  Stream<Duration> get onPositionChanged => const Stream<Duration>.empty();

  @override
  Stream<Duration> get onDurationChanged => const Stream<Duration>.empty();

  @override
  Stream<bool> get onPlayingChanged => const Stream<bool>.empty();

  @override
  Stream<void> get onPlayerComplete => const Stream<void>.empty();

  @override
  Future<void> setSource(Source source) async => this.source = source;

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<Duration?> getCurrentPosition() async => Duration.zero;

  @override
  Future<Duration?> getDuration() async => null;

  @override
  Future<void> dispose() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory testDirectory;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    testDirectory = await Directory.systemTemp.createTemp('mixgo-library-');
    await SQLHelper.configureForTesting(
      factory: databaseFactoryFfi,
      path: path.join(testDirectory.path, 'library.db'),
    );
  });

  tearDown(() async {
    await SQLHelper.resetForTesting();
    await testDirectory.delete(recursive: true);
  });

  test(
    'loads first, second, and further imported audio into the right deck',
    () async {
      final audioData = await rootBundle.load('assets/audio/acid_rain.mp3');
      final firstBytes = Uint8List.fromList(
        audioData.buffer.asUint8List(
          audioData.offsetInBytes,
          audioData.lengthInBytes,
        ),
      );
      final secondBytes = makePulsedWav(bpm: 120);
      final thirdBytes = makePulsedWav(bpm: 90);
      final repository = SongRepository(loadAsset: (_) async => jsonEncode([]));
      await repository.importAudio(fileName: 'first.mp3', bytes: firstBytes);
      await repository.importAudio(fileName: 'second.wav', bytes: secondBytes);
      await repository.importAudio(fileName: 'third.wav', bytes: thirdBytes);

      final songs = await repository.getAllSongs();
      final players = <_CapturingPlayer>[];
      final engine = DeckAudioEngine(
        songRepository: repository,
        createPlayer: () {
          final player = _CapturingPlayer();
          players.add(player);
          return player;
        },
      );
      addTearDown(engine.dispose);

      expect(songs, hasLength(3));
      await engine.loadSong(0, songs[0]);
      await engine.loadSong(1, songs[1]);
      await engine.loadSong(0, songs[2]);

      expect(players[0].source, isA<DeviceFileSource>());
      expect(players[1].source, isA<DeviceFileSource>());
      expect(
        await File((players[0].source as DeviceFileSource).path).readAsBytes(),
        thirdBytes,
      );
      expect(
        await File((players[1].source as DeviceFileSource).path).readAsBytes(),
        secondBytes,
      );
      expect(engine.songForDeck(0)?.title, 'third');
      expect(engine.songForDeck(1)?.title, 'second');
    },
  );
}
