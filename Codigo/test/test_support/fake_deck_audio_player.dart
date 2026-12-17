import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:mixgo/services/deck_audio_engine.dart';

class FakeDeckAudioPlayer implements DeckAudioPlayer {
  final _positionEvents = StreamController<Duration>.broadcast(sync: true);
  final _durationEvents = StreamController<Duration>.broadcast(sync: true);
  final _playingEvents = StreamController<bool>.broadcast(sync: true);
  final _completionEvents = StreamController<void>.broadcast(sync: true);

  Source? source;
  Duration position = Duration.zero;
  Duration duration = const Duration(minutes: 1);
  bool isPlaying = false;
  double volume = 1;
  int disposeCalls = 0;
  final List<String> operations = [];

  @override
  Stream<Duration> get onPositionChanged => _positionEvents.stream;

  @override
  Stream<Duration> get onDurationChanged => _durationEvents.stream;

  @override
  Stream<bool> get onPlayingChanged => _playingEvents.stream;

  @override
  Stream<void> get onPlayerComplete => _completionEvents.stream;

  @override
  Future<void> setSource(Source source) async {
    this.source = source;
    operations.add('load');
    _durationEvents.add(duration);
  }

  @override
  Future<void> setVolume(double volume) async {
    this.volume = volume;
    operations.add('volume:$volume');
  }

  @override
  Future<void> resume() async {
    isPlaying = true;
    operations.add('resume');
    _playingEvents.add(true);
  }

  @override
  Future<void> pause() async {
    isPlaying = false;
    operations.add('pause');
    _playingEvents.add(false);
  }

  @override
  Future<void> stop() async {
    isPlaying = false;
    position = Duration.zero;
    operations.add('stop');
    _playingEvents.add(false);
  }

  @override
  Future<void> seek(Duration position) async {
    this.position = position;
    operations.add('seek:${position.inMilliseconds}');
    _positionEvents.add(position);
  }

  @override
  Future<Duration?> getCurrentPosition() async => position;

  @override
  Future<Duration?> getDuration() async => duration;

  void emitPosition(Duration value) {
    position = value;
    _positionEvents.add(value);
  }

  void complete() {
    position = duration;
    isPlaying = false;
    _positionEvents.add(position);
    _playingEvents.add(false);
    _completionEvents.add(null);
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
    await Future.wait([
      _positionEvents.close(),
      _durationEvents.close(),
      _playingEvents.close(),
      _completionEvents.close(),
    ]);
  }
}
