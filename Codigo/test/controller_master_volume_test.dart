import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixgo/repositories/song_repository.dart';
import 'package:mixgo/screens/controller_beta_screen.dart';
import 'package:mixgo/screens/controller_full_screen.dart';
import 'package:mixgo/services/app_settings.dart';
import 'package:mixgo/services/controller_session.dart';
import 'package:mixgo/services/deck_audio_engine.dart';
import 'package:mixgo/theme/mixgo_theme.dart';
import 'package:mixgo/widgets/master_volume_control.dart';

import 'test_support/fake_deck_audio_player.dart';

SongRepository _repository() => SongRepository(
  loadAsset: (_) async => jsonEncode([]),
  loadImportedSongs: () async => [],
  validateAssetAudio: (_) async => true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('master volume controls both decks and stays shared', (
    tester,
  ) async {
    final settings = AppSettings.defaults();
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
    addTearDown(session.close);

    await _pumpController(
      tester,
      settings: settings,
      session: session,
      textScale: 1,
      isFull: false,
    );
    expect(find.text('VOLUME MASTER'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    await tester.ensureVisible(find.byType(Slider));
    await tester.drag(find.byType(Slider), const Offset(-100, 0));
    await tester.pumpAndSettle();

    final betaVolume = session.masterVolume;
    expect(betaVolume, lessThan(1));
    expect(players.map((player) => player.volume), everyElement(betaVolume));
    expect(find.text('${(betaVolume * 100).round()}%'), findsOneWidget);

    await _pumpController(
      tester,
      settings: settings,
      session: session,
      textScale: 1,
      isFull: true,
    );
    expect(find.byType(MasterVolumeControl), findsOneWidget);
    expect(tester.widget<Slider>(find.byType(Slider)).value, betaVolume);
    await tester.ensureVisible(find.byType(Slider));
    await tester.drag(find.byType(Slider), const Offset(-80, 0));
    await tester.pumpAndSettle();
    expect(session.masterVolume, isNot(betaVolume));
    expect(
      players.map((player) => player.volume),
      everyElement(session.masterVolume),
    );
  });

  testWidgets('both controllers lay out at every supported text size', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final settings = AppSettings.defaults();
    final repository = _repository();
    final session = ControllerSession(
      songRepository: repository,
      audioEngine: DeckAudioEngine(
        songRepository: repository,
        createPlayer: FakeDeckAudioPlayer.new,
      ),
    );
    addTearDown(settings.dispose);
    addTearDown(session.close);

    final errors = <FlutterErrorDetails>[];
    final previousErrorHandler = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details);
      previousErrorHandler?.call(details);
    };
    addTearDown(() => FlutterError.onError = previousErrorHandler);

    for (final entry in AppSettings.textSizeOptions.entries) {
      for (final isFull in [false, true]) {
        await _pumpController(
          tester,
          settings: settings,
          session: session,
          textScale: entry.value,
          isFull: isFull,
        );
        expect(find.byType(MasterVolumeControl), findsOneWidget);
        expect(find.byType(Slider), findsOneWidget);
        await tester.ensureVisible(find.byType(Slider));
        expect(
          tester.getRect(find.byType(Slider)).bottom,
          lessThanOrEqualTo(tester.view.physicalSize.height),
        );
        expect(
          errors,
          isEmpty,
          reason:
              '${isFull ? 'Full' : 'Beta'} overflowed at ${entry.key} text size: '
              '${errors.map((error) => error.exceptionAsString()).join('\n')}',
        );
        expect(tester.takeException(), isNull);
        errors.clear();
      }
    }
  });
}

Future<void> _pumpController(
  WidgetTester tester, {
  required AppSettings settings,
  required ControllerSession session,
  required double textScale,
  required bool isFull,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: mixGoTheme(Brightness.dark),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: AppSettingsScope(
        settings: settings,
        child: isFull
            ? ControllerFullScreen(session: session)
            : ControllerBetaScreen(session: session),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
