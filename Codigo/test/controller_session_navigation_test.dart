import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixgo/main.dart';
import 'package:mixgo/repositories/song_repository.dart';
import 'package:mixgo/screens/controller_beta_screen.dart';
import 'package:mixgo/screens/controller_full_screen.dart';
import 'package:mixgo/services/app_settings.dart';
import 'package:mixgo/services/controller_session.dart';
import 'package:mixgo/services/deck_audio_engine.dart';
import 'package:mixgo/services/subscription_service.dart';

import 'test_support/authenticated_test_auth_service.dart';
import 'test_support/fake_deck_audio_player.dart';
import 'test_support/memory_subscription_store.dart';

const _songs = [
  {
    'id': 1,
    'title': 'Session Track A',
    'artist': 'Artist A',
    'duration': '1:00',
    'bpm': 124,
    'genre': 'House',
    'key': '4A',
    'energy': 8,
    'audioUrl': 'assets/audio/session-a.mp3',
  },
  {
    'id': 2,
    'title': 'Session Track B',
    'artist': 'Artist B',
    'duration': '1:00',
    'bpm': 128,
    'genre': 'Techno',
    'key': '5B',
    'energy': 9,
    'audioUrl': 'assets/audio/session-b.mp3',
  },
  {
    'id': 3,
    'title': 'Session Track C',
    'artist': 'Artist C',
    'duration': '1:00',
    'bpm': 120,
    'genre': 'Deep House',
    'key': '8A',
    'energy': 7,
    'audioUrl': 'assets/audio/session-c.mp3',
  },
];

SongRepository _repository() => SongRepository(
  loadAsset: (_) async => jsonEncode(_songs),
  loadImportedSongs: () async => [],
  validateAssetAudio: (_) async => true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Beta session survives library, settings, assistant, and Full navigation',
    (tester) async {
      final settings = AppSettings.defaults();
      final authService = await createAuthenticatedTestAuthService();
      final repository = _repository();
      final players = <FakeDeckAudioPlayer>[];
      final engine = DeckAudioEngine(
        songRepository: repository,
        createPlayer: () {
          final player = FakeDeckAudioPlayer();
          players.add(player);
          return player;
        },
      );
      final session = ControllerSession(
        songRepository: repository,
        audioEngine: engine,
      );
      addTearDown(settings.dispose);

      await tester.pumpWidget(
        MyApp(
          settings: settings,
          authService: authService,
          controllerSession: session,
          subscriptionService: SubscriptionService(
            store: MemorySubscriptionStore(),
          ),
        ),
      );
      await tester.tap(find.text('ENTRAR NO DECK'));
      await tester.pumpAndSettle();
      expect(find.byType(ControllerBetaScreen), findsOneWidget);

      await _loadSong(tester, 'track-deck-a', 'Session Track A');
      await _loadSong(tester, 'track-deck-b', 'Session Track B');
      await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.play_arrow_rounded).last);
      await tester.pumpAndSettle();

      players[0].emitPosition(const Duration(seconds: 12));
      players[1].emitPosition(const Duration(seconds: 24));
      await tester.pump();
      expect(session.deckState(0).position, const Duration(seconds: 12));
      expect(session.deckState(1).position, const Duration(seconds: 24));
      expect(find.text('0:12'), findsOneWidget);
      expect(find.text('0:24'), findsOneWidget);

      await tester.tap(find.text('Biblioteca').last);
      await tester.pumpAndSettle();
      expect(find.text('Minha Coleção'), findsOneWidget);
      await tester.tap(find.text('Controlador').last);
      await tester.pumpAndSettle();
      _expectDeckState(session, players);

      await tester.tap(find.byTooltip('Configurações'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Controlador').last);
      await tester.pumpAndSettle();
      _expectDeckState(session, players);

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.pushNamed('/assistant');
      await tester.pumpAndSettle();
      expect(find.text('SUGESTÕES DE COPILOT'), findsOneWidget);
      expect(session.deckState(0).isPlaying, isTrue);
      navigator.pop();
      await tester.pumpAndSettle();
      _expectDeckState(session, players);

      await tester.tap(find.byTooltip('Abrir Controlador Full & Monitor MIDI'));
      await tester.pumpAndSettle();
      expect(find.byType(ControllerFullScreen), findsOneWidget);
      expect(find.text('Session Track A'), findsOneWidget);
      expect(find.text('Session Track B'), findsOneWidget);
      expect(find.byIcon(Icons.pause_rounded), findsNWidgets(2));

      await tester.tap(find.byIcon(Icons.pause_rounded).first);
      await tester.pumpAndSettle();
      expect(session.deckState(0).isPlaying, isFalse);
      expect(players[0].operations, contains('pause'));
      expect(session.deckState(1).isPlaying, isTrue);

      await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
      await tester.pumpAndSettle();
      expect(session.deckState(0).isPlaying, isTrue);
      expect(
        players[0].operations.where((item) => item == 'resume'),
        hasLength(2),
      );

      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.byType(ControllerBetaScreen), findsOneWidget);
      _expectDeckState(session, players);
      expect(players, hasLength(2));
      await tester.runAsync(session.close);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'natural completion, replacement track, and app close are owned by the session',
    (tester) async {
      final settings = AppSettings.defaults();
      final authService = await createAuthenticatedTestAuthService();
      final repository = _repository();
      final players = <FakeDeckAudioPlayer>[];
      final session = ControllerSession(
        songRepository: repository,
        audioEngine: DeckAudioEngine(
          songRepository: repository,
          createPlayer: () {
            final player = FakeDeckAudioPlayer();
            players.add(player);
            return player;
          },
        ),
      );
      addTearDown(settings.dispose);

      await session.loadSong(0, (await repository.getAllSongs())[0]);
      await session.setDeckPlaying(0, true);
      players[0].emitPosition(const Duration(seconds: 59));
      players[0].complete();
      expect(session.deckState(0).isPlaying, isFalse);
      expect(session.deckState(0).position, const Duration(minutes: 1));

      await session.setDeckPlaying(0, true);
      expect(players[0].operations, contains('seek:0'));
      await session.setDeckPlaying(0, false);
      await session.loadSong(0, (await repository.getAllSongs())[1]);
      expect(session.deckState(0).song?.title, 'Session Track B');
      expect(session.deckState(0).position, Duration.zero);
      expect(session.deckState(0).isPlaying, isFalse);

      await tester.pumpWidget(
        MyApp(
          settings: settings,
          authService: authService,
          controllerSession: session,
          subscriptionService: SubscriptionService(
            store: MemorySubscriptionStore(),
          ),
        ),
      );
      expect(players, hasLength(2));
      await tester.runAsync(session.close);
      await tester.pumpWidget(const SizedBox.shrink());

      expect(session.audioEngine.isDisposed, isTrue);
      expect(players.map((player) => player.disposeCalls), everyElement(1));
      expect(() => session.setDeckPlaying(0, true), throwsStateError);
    },
  );
}

Future<void> _loadSong(
  WidgetTester tester,
  String deckKey,
  String title,
) async {
  await tester.tap(find.byKey(ValueKey(deckKey)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
  expect(find.text(title), findsOneWidget);
}

void _expectDeckState(
  ControllerSession session,
  List<FakeDeckAudioPlayer> players,
) {
  expect(session.deckState(0).song?.title, 'Session Track A');
  expect(session.deckState(1).song?.title, 'Session Track B');
  expect(session.deckState(0).isPlaying, isTrue);
  expect(session.deckState(1).isPlaying, isTrue);
  expect(session.deckState(0).position, const Duration(seconds: 12));
  expect(session.deckState(1).position, const Duration(seconds: 24));
  expect(players, hasLength(2));
}
