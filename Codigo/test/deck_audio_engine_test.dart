import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixgo/repositories/song_repository.dart';
import 'package:mixgo/services/deck_audio_engine.dart';

import 'test_support/fake_deck_audio_player.dart';

class _FakeDeckAudioPlayer implements DeckAudioPlayer {
  Source? source;
  Duration position = Duration.zero;
  double volume = 1;
  final List<String> operations = [];

  @override
  Stream<Duration> get onPositionChanged => const Stream<Duration>.empty();

  @override
  Stream<Duration> get onDurationChanged => const Stream<Duration>.empty();

  @override
  Stream<bool> get onPlayingChanged => const Stream<bool>.empty();

  @override
  Stream<void> get onPlayerComplete => const Stream<void>.empty();

  @override
  Future<void> setSource(Source source) async {
    this.source = source;
    operations.add('load');
  }

  @override
  Future<void> setVolume(double volume) async {
    this.volume = volume;
    operations.add('volume:$volume');
  }

  @override
  Future<void> resume() async => operations.add('resume');

  @override
  Future<void> pause() async => operations.add('pause');

  @override
  Future<void> stop() async => operations.add('stop');

  @override
  Future<void> seek(Duration position) async {
    this.position = position;
    operations.add('seek:${position.inMilliseconds}');
  }

  @override
  Future<Duration?> getCurrentPosition() async => position;

  @override
  Future<Duration?> getDuration() async => const Duration(seconds: 2);

  @override
  Future<void> dispose() async {}
}

final _songs = [
  {
    'id': 1,
    'title': 'First Track',
    'artist': 'Artist A',
    'duration': '2:00',
    'bpm': 120,
    'genre': 'House',
    'key': '4A',
    'energy': 5,
    'audioUrl': 'assets/audio/first.mp3',
  },
  {
    'id': 2,
    'title': 'Second Track',
    'artist': 'Artist B',
    'duration': '2:00',
    'bpm': 125,
    'genre': 'Techno',
    'key': '5A',
    'energy': 7,
    'audioUrl': 'assets/audio/second.mp3',
  },
];

SongRepository _repository() => SongRepository(
  loadAsset: (_) async => jsonEncode(_songs),
  loadImportedSongs: () async => [],
  validateAssetAudio: (_) async => true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'keeps independently selected tracks and players on both decks',
    () async {
      final players = <_FakeDeckAudioPlayer>[];
      final engine = DeckAudioEngine(
        songRepository: _repository(),
        createPlayer: () {
          final player = _FakeDeckAudioPlayer();
          players.add(player);
          return player;
        },
      );
      final songs = await _repository().getAllSongs();

      await engine.loadSong(0, songs[0]);
      await engine.loadSong(1, songs[1]);

      expect(engine.songForDeck(0)?.title, 'First Track');
      expect(engine.songForDeck(1)?.title, 'Second Track');
      expect(players[0].source, isA<AssetSource>());
      expect(players[1].source, isA<AssetSource>());
      expect(identical(players[0], players[1]), isFalse);

      await engine.loadSong(0, songs[1]);
      expect(engine.songForDeck(0)?.title, 'Second Track');
      expect(engine.songForDeck(1)?.title, 'Second Track');
      await engine.dispose();
    },
  );

  test(
    'play, pause, and play resumes the loaded source on the same player',
    () async {
      final players = <_FakeDeckAudioPlayer>[];
      final engine = DeckAudioEngine(
        songRepository: _repository(),
        createPlayer: () {
          final player = _FakeDeckAudioPlayer();
          players.add(player);
          return player;
        },
      );
      final song = (await _repository().getAllSongs()).first;

      await engine.loadSong(0, song);
      await engine.play(0);
      await engine.pause(0);
      await engine.play(0);

      expect(players.first.operations, [
        'stop',
        'load',
        'resume',
        'pause',
        'resume',
      ]);
      expect(engine.isPlaying(0), isTrue);
      expect(engine.isPlaying(1), isFalse);
      await engine.dispose();
    },
  );

  test(
    'master volume changes both outputs without interrupting playback',
    () async {
      final players = <_FakeDeckAudioPlayer>[];
      final engine = DeckAudioEngine(
        songRepository: _repository(),
        createPlayer: () {
          final player = _FakeDeckAudioPlayer();
          players.add(player);
          return player;
        },
      );
      final songs = await _repository().getAllSongs();

      await engine.loadSong(0, songs[0]);
      await engine.loadSong(1, songs[1]);
      await engine.play(0);
      await engine.play(1);
      await engine.setMasterVolume(0.42);

      expect(engine.masterVolume, 0.42);
      expect(players.map((player) => player.volume), everyElement(0.42));
      expect(engine.isPlaying(0), isTrue);
      expect(engine.isPlaying(1), isTrue);
      expect(players.map((player) => player.operations.last), [
        'volume:0.42',
        'volume:0.42',
      ]);
      await engine.dispose();
    },
  );

  test('jog seeks only its deck and clamps the audio position', () async {
    final players = <_FakeDeckAudioPlayer>[];
    final engine = DeckAudioEngine(
      songRepository: _repository(),
      createPlayer: () {
        final player = _FakeDeckAudioPlayer();
        players.add(player);
        return player;
      },
    );
    final songs = await _repository().getAllSongs();
    await engine.loadSong(0, songs[0]);
    await engine.loadSong(1, songs[1]);
    players[0].position = const Duration(milliseconds: 300);
    players[1].position = const Duration(milliseconds: 500);

    await engine.jog(0, 2);
    await engine.jog(1, -30);

    expect(players[0].position, const Duration(milliseconds: 370));
    expect(players[1].position, Duration.zero);
    await engine.dispose();
  });

  test('cannot play a deck without a loaded track', () async {
    final engine = DeckAudioEngine(
      songRepository: _repository(),
      createPlayer: _FakeDeckAudioPlayer.new,
    );

    await expectLater(engine.play(0), throwsA(isA<StateError>()));
    await engine.dispose();
  });

  test(
    'tracks position, duration, natural completion, and replay from start',
    () async {
      final players = <FakeDeckAudioPlayer>[];
      final engine = DeckAudioEngine(
        songRepository: _repository(),
        createPlayer: () {
          final player = FakeDeckAudioPlayer();
          players.add(player);
          return player;
        },
      );
      final song = (await _repository().getAllSongs()).first;

      await engine.loadSong(0, song);
      expect(engine.stateForDeck(0).duration, const Duration(minutes: 1));

      await engine.play(0);
      players[0].emitPosition(const Duration(seconds: 18));
      expect(engine.stateForDeck(0).position, const Duration(seconds: 18));
      expect(engine.stateForDeck(0).isPlaying, isTrue);

      players[0].complete();
      expect(engine.stateForDeck(0).position, const Duration(minutes: 1));
      expect(engine.stateForDeck(0).isPlaying, isFalse);

      await engine.play(0);
      expect(players[0].operations, contains('seek:0'));
      expect(engine.stateForDeck(0).isPlaying, isTrue);

      await engine.dispose();
      expect(players.map((player) => player.disposeCalls), everyElement(1));
    },
  );
}
