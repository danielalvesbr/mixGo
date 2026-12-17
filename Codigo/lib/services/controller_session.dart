import 'dart:async';

import 'package:flutter/widgets.dart';

import '../models/song.dart';
import '../repositories/song_repository.dart';
import 'deck_audio_engine.dart';

final controllerRouteObserver = RouteObserver<ModalRoute<void>>();

class ControllerSession extends ChangeNotifier {
  ControllerSession({
    required this.songRepository,
    DeckAudioEngine? audioEngine,
  }) : audioEngine =
           audioEngine ?? DeckAudioEngine(songRepository: songRepository) {
    _audioChanges = this.audioEngine.stateChanges.listen((_) {
      if (!_closing) notifyListeners();
    });
  }

  final SongRepository songRepository;
  final DeckAudioEngine audioEngine;
  late final StreamSubscription<DeckAudioStateChange> _audioChanges;

  final _betaHotCue = [false, false];
  final _fullHeadphoneCue = [false, false];
  final _fullActiveMode = [0, 0];
  final _fullActivePads = [
    List<int?>.filled(4, null),
    List<int?>.filled(4, null),
  ];
  final _fullFaders = [0.68, 0.56];
  final _fullKnobs = [
    [0.5, 0.5, 0.5],
    [0.5, 0.5, 0.5],
  ];

  double _fullCrossfader = 0.5;
  int? _betaDeckBScore;
  Future<void>? _closeFuture;
  bool _closing = false;
  bool _notifierDisposed = false;

  DeckAudioState deckState(int deck) =>
      audioEngine.stateForDeck(_deckIndex(deck));

  int? get betaDeckBScore => _betaDeckBScore;

  double get masterVolume => audioEngine.masterVolume;

  Future<void> setMasterVolume(double value) {
    _ensureOpen();
    final operation = audioEngine.setMasterVolume(value);
    notifyListeners();
    return operation;
  }

  bool betaHotCueForDeck(int deck) => _betaHotCue[_deckIndex(deck)];

  void toggleBetaHotCue(int deck) {
    final index = _deckIndex(deck);
    _betaHotCue[index] = !_betaHotCue[index];
    notifyListeners();
  }

  void setBetaDeckBScore(int? score) {
    if (_betaDeckBScore == score) return;
    _betaDeckBScore = score;
    notifyListeners();
  }

  bool fullHeadphoneCueForDeck(int deck) => _fullHeadphoneCue[_deckIndex(deck)];

  void toggleFullHeadphoneCue(int deck) {
    final index = _deckIndex(deck);
    _fullHeadphoneCue[index] = !_fullHeadphoneCue[index];
    notifyListeners();
  }

  int fullActiveModeForDeck(int deck) => _fullActiveMode[_deckIndex(deck)];

  void setFullActiveMode(int deck, int mode) {
    if (mode < 0 || mode >= 4) {
      throw RangeError.range(mode, 0, 3, 'mode');
    }
    final index = _deckIndex(deck);
    if (_fullActiveMode[index] == mode) return;
    _fullActiveMode[index] = mode;
    notifyListeners();
  }

  int? fullActivePadForDeck(int deck) {
    final index = _deckIndex(deck);
    return _fullActivePads[index][_fullActiveMode[index]];
  }

  void setFullActivePad(int deck, int padIndex) {
    if (padIndex < 0 || padIndex >= 4) {
      throw RangeError.range(padIndex, 0, 3, 'padIndex');
    }
    final index = _deckIndex(deck);
    final mode = _fullActiveMode[index];
    if (_fullActivePads[index][mode] == padIndex) return;
    _fullActivePads[index][mode] = padIndex;
    notifyListeners();
  }

  double fullFaderForDeck(int deck) => _fullFaders[_deckIndex(deck)];

  void setFullFader(int deck, double value) {
    final index = _deckIndex(deck);
    if (_fullFaders[index] == value) return;
    _fullFaders[index] = value;
    notifyListeners();
  }

  List<double> fullKnobsForDeck(int deck) =>
      List<double>.unmodifiable(_fullKnobs[_deckIndex(deck)]);

  void setFullKnob(int deck, int knob, double value) {
    if (knob < 0 || knob >= 3) {
      throw RangeError.range(knob, 0, 2, 'knob');
    }
    final index = _deckIndex(deck);
    if (_fullKnobs[index][knob] == value) return;
    _fullKnobs[index][knob] = value;
    notifyListeners();
  }

  double get fullCrossfader => _fullCrossfader;

  void setFullCrossfader(double value) {
    if (_fullCrossfader == value) return;
    _fullCrossfader = value;
    notifyListeners();
  }

  Future<void> loadSong(int deck, Song song) {
    _ensureOpen();
    return audioEngine.loadSong(deck, song);
  }

  Future<void> setDeckPlaying(int deck, bool shouldPlay) {
    _ensureOpen();
    return shouldPlay ? audioEngine.play(deck) : audioEngine.pause(deck);
  }

  Future<void> jog(int deck, int ticks) {
    _ensureOpen();
    return audioEngine.jog(deck, ticks);
  }

  Future<void> close() => _closeFuture ??= _closeOwnedResources();

  @override
  void dispose() {
    if (!_notifierDisposed) {
      _notifierDisposed = true;
      super.dispose();
    }
    unawaited(
      close().catchError((Object error, StackTrace stackTrace) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'controller session shutdown',
          ),
        );
      }),
    );
  }

  Future<void> _closeOwnedResources() async {
    _closing = true;
    try {
      await _audioChanges.cancel();
      await audioEngine.dispose();
    } finally {
      if (!_notifierDisposed) {
        _notifierDisposed = true;
        super.dispose();
      }
    }
  }

  void _ensureOpen() {
    if (_closing) {
      throw StateError('A sessão da controladora foi encerrada.');
    }
  }

  int _deckIndex(int deck) {
    if (deck < 0 || deck > 1) {
      throw RangeError.range(deck, 0, 1, 'deck');
    }
    return deck;
  }
}

String formatPlaybackTime(Duration? duration) {
  if (duration == null) return '--:--';
  final seconds = duration.inSeconds;
  final minutesLabel = (seconds ~/ 60).toString();
  final secondsLabel = (seconds % 60).toString().padLeft(2, '0');
  return '$minutesLabel:$secondsLabel';
}
