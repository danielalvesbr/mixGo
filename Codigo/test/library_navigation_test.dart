import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixgo/repositories/song_repository.dart';
import 'package:mixgo/screens/controller_beta_screen.dart';
import 'package:mixgo/screens/library_screen.dart';
import 'package:mixgo/services/app_settings.dart';
import 'package:mixgo/services/controller_session.dart';
import 'package:mixgo/services/deck_audio_engine.dart';
import 'package:mixgo/sql_helper.dart';
import 'package:mixgo/theme/mixgo_theme.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _songs = [
  {
    'id': 1,
    'title': 'Midnight Groove',
    'artist': 'Luna Eclipse',
    'duration': '3:45',
    'bpm': 124,
    'genre': 'House',
    'key': '4A',
    'energy': 8,
    'audioUrl': 'assets/audio/test.mp3',
  },
  {
    'id': 2,
    'title': 'Neon Pulse',
    'artist': 'Cyber Beat',
    'duration': '4:12',
    'bpm': 128,
    'genre': 'Techno',
    'key': '5B',
    'energy': 9,
    'audioUrl': 'assets/audio/second-test.mp3',
  },
  {
    'id': 3,
    'title': 'Deep Waves',
    'artist': 'DJ Subzero',
    'duration': '3:20',
    'bpm': 120,
    'genre': 'Deep House',
    'key': '8A',
    'energy': 7,
    'audioUrl': 'assets/audio/third-test.mp3',
  },
];

SongRepository _repository() => SongRepository(
  loadAsset: (_) async => jsonEncode(_songs),
  loadImportedSongs: () async => [],
  validateAssetAudio: (_) async => true,
);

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

Future<void> _pumpController(WidgetTester tester) async {
  final settings = AppSettings.defaults();
  final repository = _repository();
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
        LibraryScreen.routeName: (_) => LibraryScreen(repository: repository),
      },
      home: AppSettingsScope(
        settings: settings,
        child: ControllerBetaScreen(session: session),
      ),
    ),
  );
  await _pumpUntilFound(tester, find.byKey(const ValueKey('track-deck-a')));
}

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 20; attempt++) {
    if (tester.any(finder)) return;
    await tester.pump(const Duration(milliseconds: 50));
  }
  fail('Widget not found: $finder');
}

Future<void> _waitForSnackBarText(WidgetTester tester, String message) async {
  final finder = find.text(message);
  for (var attempt = 0; attempt < 40; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    if (tester.any(finder)) return;
  }
  final visibleMessages = tester
      .widgetList<SnackBar>(find.byType(SnackBar))
      .map((snackBar) => snackBar.content)
      .whereType<Text>()
      .map((text) => text.data)
      .join(', ');
  fail('SnackBar "$message" not found. Visible SnackBars: $visibleMessages');
}

Future<void> _loadSongIntoDeck(WidgetTester tester, int deckIndex) async {
  final deckKey = ValueKey('track-deck-${deckIndex == 0 ? 'a' : 'b'}');
  await tester.tap(find.byKey(deckKey));
  await tester.pumpAndSettle();
  expect(find.text('Minha Coleção'), findsOneWidget);

  await tester.tap(find.text('Deep Waves'));
  await tester.pumpAndSettle();

  expect(
    find.descendant(of: find.byKey(deckKey), matching: find.text('Deep Waves')),
    findsOneWidget,
  );
  expect(
    find.descendant(
      of: find.byKey(ValueKey('track-deck-${deckIndex == 0 ? 'b' : 'a'}')),
      matching: find.text('Toque p/ Carregar'),
    ),
    findsOneWidget,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('library contains one playable seed and no static filters', (
    tester,
  ) async {
    final repository = SongRepository(loadImportedSongs: () async => []);
    await tester.pumpWidget(
      MaterialApp(
        theme: mixGoTheme(Brightness.dark),
        home: LibraryScreen(repository: repository),
      ),
    );
    await _pumpUntilFound(tester, find.text('Acid Rain'));

    expect(find.text('Acid Rain'), findsOneWidget);
    expect(find.text('Groove Dealer'), findsNothing);
    expect(find.text('Samba de Sol'), findsNothing);
    expect(find.text('120-128 BPM'), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
  });

  testWidgets('selecting a song for Deck A returns it to Deck A', (
    tester,
  ) async {
    await _pumpController(tester);

    await _loadSongIntoDeck(tester, 0);
  });

  testWidgets('selecting a song for Deck B returns it to Deck B', (
    tester,
  ) async {
    await _pumpController(tester);

    await _loadSongIntoDeck(tester, 1);
  });

  testWidgets('general library navigation returns the selected target deck', (
    tester,
  ) async {
    await _pumpController(tester);

    await tester.tap(find.text('Biblioteca'));
    await tester.pumpAndSettle();
    await _pumpUntilFound(tester, find.text('Minha Coleção'));
    expect(find.byType(LibraryScreen), findsOneWidget);

    await tester.tap(find.text('Deep Waves'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Carregar "Deep Waves" no Deck B'));
    await tester.pumpAndSettle();

    expect(find.byType(ControllerBetaScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('track-deck-b')),
        matching: find.text('Deep Waves'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('track-deck-a')),
        matching: find.text('Toque p/ Carregar'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('library exposes load errors and can retry', (tester) async {
    var attempts = 0;
    final repository = SongRepository(
      loadAsset: (_) async {
        attempts++;
        if (attempts == 1) throw StateError('asset unavailable');
        return jsonEncode(_songs);
      },
      loadImportedSongs: () async => [],
      validateAssetAudio: (_) async => true,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: mixGoTheme(Brightness.dark),
        home: LibraryScreen(repository: repository),
      ),
    );
    await _pumpUntilFound(
      tester,
      find.text('Não foi possível carregar as músicas.'),
    );
    expect(find.textContaining('asset unavailable'), findsOneWidget);

    await tester.tap(find.text('Tentar novamente'));
    await tester.pump();
    await _pumpUntilFound(tester, find.text('Midnight Groove'));

    expect(attempts, 2);
  });

  testWidgets(
    'empty library shows empty state and search filters real tracks',
    (tester) async {
      final emptyRepository = SongRepository(
        loadAsset: (_) async => '[]',
        loadImportedSongs: () async => [],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: mixGoTheme(Brightness.dark),
          home: LibraryScreen(repository: emptyRepository),
        ),
      );
      await _pumpUntilFound(tester, find.text('Nenhuma música disponível.'));
      expect(find.text('Nenhuma música disponível.'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: mixGoTheme(Brightness.dark),
          home: LibraryScreen(
            key: const ValueKey('populated-library'),
            repository: _repository(),
          ),
        ),
      );
      await _pumpUntilFound(tester, find.text('Neon Pulse'));
      await tester.enterText(find.byType(TextField), 'Neon');
      await tester.pumpAndSettle();

      expect(find.text('Neon Pulse'), findsOneWidget);
      expect(find.text('Midnight Groove'), findsNothing);
    },
  );

  testWidgets(
    'importing duplicate and unsupported files shows clear feedback in UI',
    (tester) async {
      sqfliteFfiInit();
      final tempDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('mixgo-ui-import-'),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() async {
          await SQLHelper.resetForTesting();
          await tempDir!.delete(recursive: true);
        });
      });
      final mp3Bytes = await tester.runAsync(() async {
        await SQLHelper.configureForTesting(
          factory: databaseFactoryFfi,
          path: path.join(tempDir!.path, 'ui_import.db'),
        );
        await SQLHelper.database;
        final data = await rootBundle.load('assets/audio/acid_rain.mp3');
        return Uint8List.fromList(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      });
      var pickCount = 0;
      final repository = SongRepository(loadAsset: (_) async => '[]');

      await tester.pumpWidget(
        MaterialApp(
          theme: mixGoTheme(Brightness.dark),
          home: LibraryScreen(
            repository: repository,
            pickAudioFile: () async {
              pickCount++;
              if (pickCount == 3) {
                return _FakePlatformFile(
                  name: 'notas.txt',
                  bytes: Uint8List.fromList([1, 2, 3]),
                );
              }
              return _FakePlatformFile(
                name: pickCount == 1 ? 'Set Novo.mp3' : 'Copia Set Novo.mp3',
                bytes: mp3Bytes!,
              );
            },
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      expect(find.text('Importar'), findsOneWidget);

      await tester.tap(find.text('Importar'));
      await _waitForSnackBarText(tester, '"Set Novo" foi adicionada.');

      await tester.tap(find.text('Importar'));
      await _waitForSnackBarText(tester, '"Set Novo" já está na biblioteca.');

      await tester.tap(find.text('Importar'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Formato de áudio não suportado.'), findsOneWidget);
    },
  );
}

final class _FakePlatformFile extends PlatformFile {
  _FakePlatformFile({required this.name, required this.bytes});

  @override
  final String name;

  final Uint8List bytes;

  @override
  Uri get uri => Uri.file(name);

  @override
  Never get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => bytes.length;

  @override
  Future<int?> length() async => bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => bytes;

  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(bytes);
}
