import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../models/song.dart';
import '../repositories/song_repository.dart';

abstract interface class DeckAudioPlayer {
  Stream<Duration> get onPositionChanged;

  Stream<Duration> get onDurationChanged;

  Stream<bool> get onPlayingChanged;

  Stream<void> get onPlayerComplete;

  Future<void> setSource(Source source);

  Future<void> setVolume(double volume);

  Future<void> resume();

  Future<void> pause();

  Future<void> stop();

  Future<void> seek(Duration position);

  Future<Duration?> getCurrentPosition();

  Future<Duration?> getDuration();

  Future<void> dispose();
}

class AudioplayersDeckAudioPlayer implements DeckAudioPlayer {
  AudioplayersDeckAudioPlayer() : _player = AudioPlayer();

  final AudioPlayer _player;

  @override
  Stream<Duration> get onPositionChanged => _player.onPositionChanged;

  @override
  Stream<Duration> get onDurationChanged => _player.onDurationChanged;

  @override
  Stream<bool> get onPlayingChanged =>
      _player.onPlayerStateChanged.map((state) => state == PlayerState.playing);

  @override
  Stream<void> get onPlayerComplete => _player.onPlayerComplete;

  @override
  Future<void> setSource(Source source) => _player.setSource(source);

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> resume() => _player.resume();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<Duration?> getCurrentPosition() => _player.getCurrentPosition();

  @override
  Future<Duration?> getDuration() => _player.getDuration();

  @override
  Future<void> dispose() => _player.dispose();
}

@immutable
class DeckAudioState {
  const DeckAudioState({
    this.song,
    this.isPlaying = false,
    this.position = Duration.zero,
    this.duration,
    this.isLoading = false,
  });

  final Song? song;
  final bool isPlaying;
  final Duration position;
  final Duration? duration;
  final bool isLoading;

  DeckAudioState copyWith({
    Song? song,
    bool clearSong = false,
    bool? isPlaying,
    Duration? position,
    Duration? duration,
    bool clearDuration = false,
    bool? isLoading,
  }) => DeckAudioState(
    song: clearSong ? null : song ?? this.song,
    isPlaying: isPlaying ?? this.isPlaying,
    position: position ?? this.position,
    duration: clearDuration ? null : duration ?? this.duration,
    isLoading: isLoading ?? this.isLoading,
  );
}

class DeckAudioStateChange {
  const DeckAudioStateChange({required this.deck, required this.state});

  final int deck;
  final DeckAudioState state;
}

class DeckAudioEngine {
  DeckAudioEngine({
    required SongRepository songRepository,
    DeckAudioPlayer Function()? createPlayer,
  }) : // Keep the public named argument while the backing field remains private.
       // ignore: prefer_initializing_formals
       _songRepository = songRepository,
       _players = List<DeckAudioPlayer>.generate(
         2,
         (_) => (createPlayer ?? AudioplayersDeckAudioPlayer.new)(),
       ) {
    for (var deck = 0; deck < _players.length; deck++) {
      final player = _players[deck];
      _subscriptions
        ..add(
          player.onPositionChanged.listen(
            (position) => _onPositionChanged(deck, position),
            onError: _onPlayerError,
          ),
        )
        ..add(
          player.onDurationChanged.listen(
            (duration) => _onDurationChanged(deck, duration),
            onError: _onPlayerError,
          ),
        )
        ..add(
          player.onPlayingChanged.listen(
            (isPlaying) => _onPlayingChanged(deck, isPlaying),
            onError: _onPlayerError,
          ),
        )
        ..add(
          player.onPlayerComplete.listen(
            (_) => _onPlayerComplete(deck),
            onError: _onPlayerError,
          ),
        );
    }
  }

  static const jogMillisecondsPerTick = 35;

  final SongRepository _songRepository;
  final List<DeckAudioPlayer> _players;
  final List<DeckAudioState> _states = List<DeckAudioState>.filled(
    2,
    const DeckAudioState(),
  );
  final List<Future<void>> _operations = List<Future<void>>.filled(
    2,
    Future<void>.value(),
  );
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final StreamController<DeckAudioStateChange> _stateChanges =
      StreamController<DeckAudioStateChange>.broadcast(sync: true);

  Future<void>? _disposeFuture;
  Completer<void>? _operationsIdle;
  int _pendingOperations = 0;
  bool _disposed = false;
  double _masterVolume = 1;

  Stream<DeckAudioStateChange> get stateChanges => _stateChanges.stream;

  bool get isDisposed => _disposed;

  double get masterVolume => _masterVolume;

  DeckAudioState stateForDeck(int deck) => _states[_deckIndex(deck)];

  Song? songForDeck(int deck) => stateForDeck(deck).song;

  bool isPlaying(int deck) => stateForDeck(deck).isPlaying;

  Future<void> setMasterVolume(double volume) {
    if (!volume.isFinite || volume < 0 || volume > 1) {
      throw ArgumentError.value(volume, 'volume', 'Must be between 0 and 1.');
    }
    if (_disposed) {
      return Future<void>.error(StateError('O motor de áudio foi encerrado.'));
    }
    if (_masterVolume == volume) return Future<void>.value();

    _masterVolume = volume;
    return Future.wait<void>([
      for (var deck = 0; deck < _players.length; deck++)
        _enqueue(deck, () => _players[deck].setVolume(volume)),
    ]);
  }

  Future<void> loadSong(int deck, Song song) {
    final index = _deckIndex(deck);
    return _enqueue(index, () async {
      _setState(index, _states[index].copyWith(isLoading: true));
      try {
        final source = await _songRepository.audioSourceFor(song);
        final player = _players[index];
        await player.stop();
        try {
          await player.setSource(source);
        } catch (_) {
          _setState(
            index,
            _states[index].copyWith(
              clearSong: true,
              isPlaying: false,
              position: Duration.zero,
              clearDuration: true,
            ),
          );
          rethrow;
        }

        _setState(
          index,
          _states[index].copyWith(
            song: song,
            isPlaying: false,
            position: Duration.zero,
            clearDuration: true,
          ),
        );
        final position = await player.getCurrentPosition() ?? Duration.zero;
        final duration = await player.getDuration();
        _setState(
          index,
          _states[index].copyWith(
            position: _boundedPosition(position, duration),
            duration: duration,
            clearDuration: duration == null,
            isLoading: false,
          ),
        );
      } catch (_) {
        _setState(index, _states[index].copyWith(isLoading: false));
        rethrow;
      }
    });
  }

  Future<void> play(int deck) {
    final index = _deckIndex(deck);
    return _enqueue(index, () async {
      final state = _states[index];
      if (state.song == null) {
        throw StateError('Nenhuma música carregada neste deck.');
      }
      if (state.isPlaying) return;

      final duration = state.duration;
      if (duration != null &&
          duration > Duration.zero &&
          state.position >= duration) {
        await _players[index].seek(Duration.zero);
        _setState(index, state.copyWith(position: Duration.zero));
      }
      await _players[index].resume();
      _setState(index, _states[index].copyWith(isPlaying: true));
    });
  }

  Future<void> pause(int deck) {
    final index = _deckIndex(deck);
    return _enqueue(index, () async {
      if (!_states[index].isPlaying) return;
      await _players[index].pause();
      _setState(index, _states[index].copyWith(isPlaying: false));
    });
  }

  Future<void> jog(int deck, int ticks) {
    final index = _deckIndex(deck);
    if (ticks == 0) return Future<void>.value();

    return _enqueue(index, () async {
      if (_states[index].song == null) return;
      final player = _players[index];
      final current = await player.getCurrentPosition() ?? Duration.zero;
      final duration = await player.getDuration() ?? _states[index].duration;
      final targetMilliseconds =
          current.inMilliseconds + ticks * jogMillisecondsPerTick;
      final upperBound = duration?.inMilliseconds;
      final boundedMilliseconds = targetMilliseconds
          .clamp(0, upperBound ?? targetMilliseconds)
          .toInt();
      final position = Duration(milliseconds: boundedMilliseconds);
      await player.seek(position);
      _setState(
        index,
        _states[index].copyWith(
          position: _boundedPosition(position, duration),
          duration: duration,
          clearDuration: duration == null,
        ),
      );
    });
  }

  Future<void> dispose() => _disposeFuture ??= _dispose();

  Future<void> _dispose() async {
    _disposed = true;
    if (_pendingOperations > 0) await _operationsIdle!.future;
    try {
      await Future.wait(
        _subscriptions.map((subscription) => subscription.cancel()),
      );
      await Future.wait(_players.map((player) => player.dispose()));
    } finally {
      await _stateChanges.close();
    }
  }

  Future<void> _enqueue(int deck, Future<void> Function() operation) {
    if (_disposed) {
      return Future<void>.error(StateError('O motor de áudio foi encerrado.'));
    }
    final previous = _operations[deck];
    final result = Completer<void>();
    final finished = Completer<void>();
    _pendingOperations++;
    _operationsIdle ??= Completer<void>();
    _operations[deck] = finished.future;
    unawaited(() async {
      try {
        await previous;
        if (_disposed) {
          throw StateError('O motor de áudio foi encerrado.');
        }
        await operation();
        result.complete();
      } catch (error, stackTrace) {
        result.completeError(error, stackTrace);
      } finally {
        finished.complete();
        _pendingOperations--;
        if (_pendingOperations == 0) {
          _operationsIdle!.complete();
          _operationsIdle = null;
        }
      }
    }());
    return result.future;
  }

  void _onPositionChanged(int deck, Duration position) {
    final state = _states[deck];
    if (_disposed || state.song == null || state.isLoading) return;
    _setState(
      deck,
      state.copyWith(position: _boundedPosition(position, state.duration)),
    );
  }

  void _onDurationChanged(int deck, Duration duration) {
    final state = _states[deck];
    if (_disposed || state.song == null || state.isLoading) return;
    _setState(
      deck,
      state.copyWith(
        duration: duration,
        position: _boundedPosition(state.position, duration),
      ),
    );
  }

  void _onPlayingChanged(int deck, bool isPlaying) {
    final state = _states[deck];
    if (_disposed || state.song == null || state.isLoading) return;
    if (state.isPlaying == isPlaying) return;
    _setState(deck, state.copyWith(isPlaying: isPlaying));
  }

  void _onPlayerComplete(int deck) {
    final state = _states[deck];
    if (_disposed || state.song == null || state.isLoading) return;
    _setState(
      deck,
      state.copyWith(
        isPlaying: false,
        position: state.duration ?? state.position,
      ),
    );
  }

  void _onPlayerError(Object error, StackTrace stackTrace) {
    debugPrint('[AUDIO] Erro no stream do player: ${error.runtimeType}');
  }

  void _setState(int deck, DeckAudioState state) {
    if (_disposed) return;
    _states[deck] = state;
    _stateChanges.add(DeckAudioStateChange(deck: deck, state: state));
  }

  int _deckIndex(int deck) {
    if (deck < 0 || deck > 1) {
      throw RangeError.range(deck, 0, 1, 'deck');
    }
    return deck;
  }

  Duration _boundedPosition(Duration position, Duration? duration) {
    if (duration == null || position <= duration) return position;
    return duration;
  }
}
