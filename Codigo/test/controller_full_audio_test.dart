import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixgo/repositories/song_repository.dart';
import 'package:mixgo/screens/controller_full_screen.dart';
import 'package:mixgo/screens/library_screen.dart';
import 'package:mixgo/services/app_settings.dart';
import 'package:mixgo/services/controller_session.dart';
import 'package:mixgo/services/deck_audio_engine.dart';
import 'package:mixgo/services/midi_service.dart';
import 'package:mixgo/theme/mixgo_theme.dart';

const _songs = [
  {
    'id': 1,
    'title': 'First Full Track',
    'artist': 'Artist A',
    'duration': '3:45',
    'bpm': 124,
    'genre': 'House',
    'key': '4A',
    'energy': 8,
    'audioUrl': 'assets/audio/first.mp3',
  },
  {
    'id': 2,
    'title': 'Second Full Track',
    'artist': 'Artist B',
    'duration': '4:12',
    'bpm': 128,
    'genre': 'Techno',
    'key': '5B',
    'energy': 9,
    'audioUrl': 'assets/audio/second.mp3',
  },
];

class _FakeDeckAudioPlayer implements DeckAudioPlayer {
  @override
  Stream<Duration> get onPositionChanged => const Stream<Duration>.empty();

  @override
  Stream<Duration> get onDurationChanged => const Stream<Duration>.empty();

  @override
  Stream<bool> get onPlayingChanged => const Stream<bool>.empty();

  @override
  Stream<void> get onPlayerComplete => const Stream<void>.empty();

  @override
  Future<void> setSource(Source source) async {}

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
  Future<Duration?> getDuration() async => const Duration(minutes: 5);

  @override
  Future<void> dispose() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Full controls update deck state and emit MIDI messages', (
    tester,
  ) async {
    final settings = AppSettings.defaults();
    final repository = SongRepository(
      loadAsset: (_) async => jsonEncode(_songs),
      loadImportedSongs: () async => [],
      validateAssetAudio: (_) async => true,
    );
    final session = ControllerSession(
      songRepository: repository,
      audioEngine: DeckAudioEngine(
        songRepository: repository,
        createPlayer: _FakeDeckAudioPlayer.new,
      ),
    );
    final midi = MidiService.instance;
    midi.clearLogs();
    addTearDown(settings.dispose);
    addTearDown(session.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: mixGoTheme(Brightness.dark),
        routes: {
          LibraryScreen.routeName: (_) =>
              LibraryScreen(repository: repository, isFull: true),
        },
        home: AppSettingsScope(
          settings: settings,
          child: ControllerFullScreen(session: session),
        ),
      ),
    );

    await tester.tap(find.text('Toque p/ carregar').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('First Full Track'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Toque p/ carregar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Second Full Track'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
    await tester.pumpAndSettle();
    expect(session.deckState(0).isPlaying, isTrue);
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.pause_rounded));
    await tester.pumpAndSettle();
    expect(session.deckState(0).isPlaying, isFalse);
    await tester.tap(find.byIcon(Icons.play_arrow_rounded).last);
    await tester.pumpAndSettle();
    expect(session.deckState(1).isPlaying, isTrue);
    await tester.tap(find.byIcon(Icons.pause_rounded));
    await tester.pumpAndSettle();
    expect(session.deckState(1).isPlaying, isFalse);

    await tester.tap(find.text('CUE').first);
    expect(midi.lastLog?.summary, contains('Ch1 (Deck A)'));
    expect(midi.lastLog?.summary, contains('CUE'));
    await tester.tap(find.text('CUE').last);
    expect(midi.lastLog?.summary, contains('Ch2 (Deck B)'));
    await tester.tap(find.text('PFL').first);
    expect(midi.lastLog?.summary, contains('PFL/FONE'));
    await tester.tap(find.text('PFL').last);
    expect(midi.lastLog?.summary, contains('Ch2 (Deck B)'));

    const modes = ['HOT CUE', 'LOOP', 'BEAT', 'SAMPLE'];
    const pads = ['CUE 1', '1/4', 'BEAT 1', 'SAMP 1'];
    for (var mode = 0; mode < modes.length; mode++) {
      await tester.tap(find.text(modes[mode]).first);
      await tester.pump();
      expect(midi.lastLog?.summary, contains('MODE ${modes[mode]}'));
      expect(find.text(pads[mode]), findsAtLeastNWidgets(1));
      await tester.tap(find.text(pads[mode]).first);
      expect(midi.lastLog?.summary, contains('${modes[mode]} PAD 1'));
    }
    await tester.tap(find.text('LOOP').last);
    await tester.pump();
    expect(midi.lastLog?.summary, contains('Ch2 (Deck B)'));
    await tester.tap(find.text('1/4').first);
    expect(midi.lastLog?.summary, contains('LOOP PAD 1'));
    expect(midi.lastLog?.summary, contains('Ch2 (Deck B)'));

    final knobs = find.byWidgetPredicate(
      (widget) =>
          widget is GestureDetector &&
          widget.onHorizontalDragUpdate != null &&
          widget.onVerticalDragUpdate != null,
    );
    expect(knobs, findsNWidgets(6));
    const knobLabels = ['HIGH', 'MID', 'LOW', 'HIGH', 'MID', 'LOW'];
    for (var index = 0; index < knobLabels.length; index++) {
      await tester.drag(knobs.at(index), const Offset(0, -24));
      expect(midi.lastLog?.summary, contains(knobLabels[index]));
      expect(
        midi.lastLog?.summary,
        contains(index < 3 ? 'Ch1 (Deck A)' : 'Ch2 (Deck B)'),
      );
    }

    final channelFaders = find.byWidgetPredicate(
      (widget) =>
          widget is GestureDetector &&
          widget.onVerticalDragUpdate != null &&
          widget.onHorizontalDragUpdate == null,
    );
    expect(channelFaders, findsNWidgets(2));
    for (var deck = 0; deck < 2; deck++) {
      await tester.drag(channelFaders.at(deck), const Offset(0, -30));
      expect(midi.lastLog?.summary, contains('VOLUME'));
      expect(
        midi.lastLog?.summary,
        contains(deck == 0 ? 'Ch1 (Deck A)' : 'Ch2 (Deck B)'),
      );
    }

    final crossfader = find
        .byWidgetPredicate(
          (widget) =>
              widget is GestureDetector &&
              widget.onHorizontalDragUpdate != null &&
              widget.onVerticalDragUpdate == null,
        )
        .first;
    await tester.drag(crossfader, const Offset(30, 0));
    expect(midi.lastLog?.summary, contains('CROSSFADER'));

    await tester.tap(find.byTooltip('Monitor & Dispositivos MIDI'));
    await tester.pumpAndSettle();
    expect(find.text('Dispositivo & Monitor MIDI'), findsOneWidget);
    await tester.tap(find.text('Limpar'));
    await tester.pump();
    expect(midi.lastLog, isNull);
    await tester.tap(find.text('Fechar'));
    await tester.pumpAndSettle();
  });

  testWidgets('Full selects any shared-library track independently per deck', (
    tester,
  ) async {
    final settings = AppSettings.defaults();
    final repository = SongRepository(
      loadAsset: (_) async => jsonEncode(_songs),
      loadImportedSongs: () async => [],
      validateAssetAudio: (_) async => true,
    );
    final session = ControllerSession(
      songRepository: repository,
      audioEngine: DeckAudioEngine(
        songRepository: repository,
        createPlayer: _FakeDeckAudioPlayer.new,
      ),
    );
    addTearDown(settings.dispose);
    addTearDown(session.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: mixGoTheme(Brightness.dark),
        routes: {
          LibraryScreen.routeName: (_) =>
              LibraryScreen(repository: repository, isFull: true),
        },
        home: AppSettingsScope(
          settings: settings,
          child: ControllerFullScreen(session: session),
        ),
      ),
    );

    await tester.tap(find.text('Toque p/ carregar').at(0));
    await tester.pumpAndSettle();
    expect(find.text('FULL'), findsOneWidget);
    await tester.tap(find.text('Second Full Track'));
    await tester.pumpAndSettle();
    expect(find.text('Second Full Track'), findsOneWidget);
    expect(session.audioEngine.songForDeck(0)?.title, 'Second Full Track');

    await tester.tap(find.text('Toque p/ carregar').at(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('First Full Track'));
    await tester.pumpAndSettle();

    expect(session.deckState(0).song?.title, 'Second Full Track');
    expect(session.deckState(1).song?.title, 'First Full Track');
  });
}
