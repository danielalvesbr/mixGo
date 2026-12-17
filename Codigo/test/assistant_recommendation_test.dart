import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixgo/models/ai_chat_message.dart';
import 'package:mixgo/models/song.dart';
import 'package:mixgo/repositories/song_repository.dart';
import 'package:mixgo/screens/assistant_screen.dart';
import 'package:mixgo/services/ai_chat_service.dart';
import 'package:mixgo/services/music_library_context.dart';
import 'package:mixgo/theme/mixgo_theme.dart';

void main() {
  test('classifies new recommendations, continuations, and ordinary chat', () {
    final memory = MusicRecommendationMemory();
    expect(
      _intent('Recomende músicas para uma festa', memory).kind,
      MusicRequestKind.newRecommendation,
    );
    expect(_intent('Mais opções', memory).kind, MusicRequestKind.ordinary);
    expect(_intent('O que é BPM?', memory).kind, MusicRequestKind.ordinary);
    expect(
      _intent('Minha playlist está muito grande', memory).kind,
      MusicRequestKind.ordinary,
    );

    memory.recordResponse(
      intent: const MusicRequestIntent(MusicRequestKind.newRecommendation),
      availableSongs: [
        _song(id: 1, title: 'Acid Rain'),
        _song(id: 2, title: 'Samba de Sol'),
      ],
      response: 'Primeira opção: Acid Rain. Segunda opção: Samba de Sol.',
    );

    expect(_intent('Mais opções', memory).kind, MusicRequestKind.moreOptions);
    expect(_intent('E a segunda música?', memory).referenceOrdinal, 2);
    expect(
      _intent('Qual combina com essa?', memory).kind,
      MusicRequestKind.referencePrevious,
    );
    expect(
      _intent('Tem alguma parecida?', memory).kind,
      MusicRequestKind.referencePrevious,
    );
    expect(
      _intent('Sugira outra faixa', memory).kind,
      MusicRequestKind.newRecommendation,
    );
  });

  test('keeps verified track references through multiple follow-ups', () {
    final acidRain = _song(id: 1, title: 'Acid Rain');
    final samba = _song(id: 2, title: 'Samba de Sol');
    final nightDrive = _song(id: 3, title: 'Night Drive');
    final memory = MusicRecommendationMemory();

    final firstIntent = const MusicRequestIntent(
      MusicRequestKind.newRecommendation,
    );
    memory.recordResponse(
      intent: firstIntent,
      availableSongs: [acidRain, samba, nightDrive],
      response: '1. Acid Rain; 2. Samba de Sol.',
    );

    final secondIntent = _intent('E a segunda música?', memory);
    expect(memory.referenceIdsFor(secondIntent), [samba.id]);
    memory.recordResponse(
      intent: secondIntent,
      availableSongs: [samba, acidRain, nightDrive],
      response: 'A segunda indicada era Samba de Sol.',
    );

    final followUp = _intent('Qual combina com essa?', memory);
    expect(memory.referenceIdsFor(followUp), [samba.id]);
    memory.recordResponse(
      intent: followUp,
      availableSongs: [samba, acidRain, nightDrive],
      response: 'Night Drive combina com Samba de Sol.',
    );
    expect(memory.recentlyMentionedTrackIds, [nightDrive.id, samba.id]);

    final moreOptions = _intent('Mais opções', memory);
    final selection = selectMusicLibraryContext(
      songs: [acidRain, samba, nightDrive],
      request: 'Mais opções',
      excludedTrackIds: memory.excludedTrackIds,
      recentlyMentionedTrackIds: memory.recentlyMentionedTrackIds,
    );
    final json = jsonDecode(selection.json) as Map<String, dynamic>;
    expect(moreOptions.kind, MusicRequestKind.moreOptions);
    expect((json['songs'] as List).map((song) => song['id']), [acidRain.id]);

    final newIntent = _intent('Sugira outra faixa', memory);
    final newSelection = selectMusicLibraryContext(
      songs: [acidRain, samba, nightDrive],
      request: 'Sugira outra faixa',
    );
    expect(newIntent.kind, MusicRequestKind.newRecommendation);
    expect((jsonDecode(newSelection.json)['songs'] as List).length, 3);

    expect(
      classifyMusicRequest(
        'Quais músicas eu importei na biblioteca?',
        hasPreviousRecommendation: false,
      ).kind,
      MusicRequestKind.newRecommendation,
    );
    expect(
      classifyMusicRequest(
        'Identifique o arquivo importado',
        hasPreviousRecommendation: false,
      ).kind,
      MusicRequestKind.newRecommendation,
    );

    for (var turn = 0; turn < 6; turn++) {
      memory.advanceConversationTurn();
    }
    expect(memory.hasPreviousRecommendation, isFalse);
    expect(
      classifyMusicRequest(
        'Mais opções',
        hasPreviousRecommendation: false,
      ).kind,
      MusicRequestKind.ordinary,
    );
  });

  testWidgets('normal music questions do not request the catalog', (
    tester,
  ) async {
    final provider = _CapturingProvider();
    await _pumpAssistant(
      tester,
      provider: provider,
      repository: _repository(() => [_song(id: 1, title: 'Acid Rain')]),
    );

    await _send(tester, 'O que é BPM?');
    await _send(tester, 'Minha playlist está muito grande');

    expect(provider.libraryContexts, [null, null]);
  });

  testWidgets('an empty library is sent as an empty catalog', (tester) async {
    final provider = _CapturingProvider(
      responses: ['Não há músicas disponíveis para recomendar.'],
    );
    await _pumpAssistant(
      tester,
      provider: provider,
      repository: _repository(() => []),
    );

    await _send(tester, 'Recomende músicas');

    expect(provider.libraryContexts, hasLength(1));
    expect(
      (jsonDecode(provider.libraryContexts.single!)
          as Map<String, dynamic>)['songs'],
      isEmpty,
    );
    expect(
      find.text('Não foi possível consultar a biblioteca. Tente novamente.'),
      findsNothing,
    );
  });

  testWidgets(
    'recommendations preserve references and select fresh catalog data',
    (tester) async {
      final provider = _CapturingProvider(
        responses: [
          '1. Acid Rain; 2. Samba de Sol.',
          'A segunda era Samba de Sol.',
          'Night Drive combina com Samba de Sol.',
          'Uma faixa parecida é Night Drive.',
          'Sugiro outra opção.',
          'Nova recomendação.',
        ],
      );
      var library = [
        _song(id: -1, title: 'Acid Rain'),
        _song(id: -2, title: 'Samba de Sol'),
        _song(id: -3, title: 'Night Drive'),
      ];
      await _pumpAssistant(
        tester,
        provider: provider,
        repository: _repository(() => library),
      );

      await _send(tester, 'Recomende músicas para uma festa');
      await _send(tester, 'E a segunda música?');
      expect(
        _contextSongs(provider.libraryContexts[1]),
        contains('Samba de Sol'),
      );

      await _send(tester, 'Qual combina com essa?');
      expect(
        _contextSongs(provider.libraryContexts[2]),
        contains('Samba de Sol'),
      );

      await _send(tester, 'Tem alguma parecida?');
      expect(
        _contextSongs(provider.libraryContexts[3]),
        contains('Night Drive'),
      );

      await _send(tester, 'Mais opções');
      expect(
        _contextSongs(provider.libraryContexts[4]),
        isNot(contains('Night Drive')),
      );

      library = [_song(id: -4, title: 'New Track')];
      await _send(tester, 'Sugira outra faixa');
      expect(_contextSongs(provider.libraryContexts[5]), ['New Track']);
      expect(provider.libraryContexts, hasLength(6));
    },
  );

  test('validates metadata presence, ranges, and placeholders', () {
    final missingBpm = Song.fromJson({
      'id': 1,
      'title': 'Track without BPM',
      'artist': 'Artist',
    });
    final identified120Bpm = Song.fromJson({
      'id': 9,
      'title': 'Identified 120 BPM',
      'artist': 'Known Artist',
      'bpm': 120,
    });
    final selection = selectMusicLibraryContext(
      songs: [
        missingBpm,
        identified120Bpm,
        _song(id: 2, title: 'Bad BPM', bpm: 300),
        _song(id: 3, title: 'Bad energy', energy: 11),
        _song(id: 4, title: 'Bad key', key: '99Z'),
        _song(id: 5, title: 'Local filename', artist: 'Arquivo local'),
        _song(id: 10, title: 'unknown', artist: ''),
        _song(id: 11, title: 'Real imported song', artist: 'Real Artist'),
        _song(id: 6, title: '—'),
        _song(id: 7, title: ''),
        _song(
          id: 8,
          title: 'Partial metadata',
          artist: '',
          bpm: 0,
          genre: '',
          key: '—',
          energy: 0,
        ),
      ],
      request: 'tracks',
    );
    final json = jsonDecode(selection.json) as Map<String, dynamic>;
    final tracks = (json['songs'] as List).cast<Map<String, dynamic>>();

    final missing = tracks.singleWhere((track) => track['id'] == 1);
    expect(missing, {
      'title': 'Track without BPM',
      'titleSource': 'embedded',
      'artist': 'Artist',
      'artistSource': 'embedded',
      'id': 1,
    });
    expect(tracks.singleWhere((track) => track['id'] == 9)['bpm'], 120);
    expect(
      tracks.any((track) => track['id'] == 2 && track.containsKey('bpm')),
      isFalse,
    );
    expect(
      tracks.any((track) => track['id'] == 3 && track.containsKey('energy')),
      isFalse,
    );
    expect(
      tracks.any((track) => track['id'] == 4 && track.containsKey('key')),
      isFalse,
    );
    expect(tracks.any((track) => track['artist'] == 'Arquivo local'), isFalse);
    expect(
      tracks.singleWhere((track) => track['id'] == 11)['artist'],
      'Real Artist',
    );
    expect(tracks.any((track) => track['title'] == 'unknown'), isFalse);
    expect(tracks.any((track) => track['title'] == '—'), isFalse);
    expect(tracks.any((track) => track['title'] == ''), isFalse);
    expect(tracks.any((track) => track['title'] == 'Partial metadata'), isTrue);
  });

  test('includes imported origin, filename, analysisStatus, and estimated traits in JSON', () {
    final imported = Song(
      id: -5,
      title: 'audio whatsapp 2026',
      artist: '',
      duration: '3:42',
      bpm: 128,
      genre: '',
      key: '8A',
      energy: 8,
      audioUrl: 'mixgo-import://5',
      fileName: 'audio_whatsapp_2026.wav',
      durationSeconds: 222,
      availableMetadata: {'title', 'bpm', 'energy', 'key', 'durationSeconds'},
      metadataSources: {
        'title': 'filename',
        'artist': 'unknown',
        'genre': 'unknown',
        'bpm': 'estimated',
        'energy': 'estimated',
        'key': 'estimated',
        'durationSeconds': 'container',
      },
      analysisStatus: 'completed',
      bpmConfidence: 0.92,
    );

    final selection = selectMusicLibraryContext(
      songs: [imported],
      request: 'Quais músicas eu importei?',
    );
    final decoded = jsonDecode(selection.json) as Map<String, dynamic>;
    final tracks = (decoded['songs'] as List).cast<Map<String, dynamic>>();

    expect(tracks, [
      {
        'title': 'audio whatsapp 2026',
        'titleSource': 'filename',
        'bpm': 128,
        'bpmSource': 'estimated',
        'bpmConfidence': 0.92,
        'key': '8A',
        'energy': 8,
        'energySource': 'estimated',
        'keySource': 'estimated',
        'durationSeconds': 222,
        'durationSource': 'container',
        'id': -5,
        'origin': 'imported',
        'fileName': 'audio_whatsapp_2026.wav',
        'analysisStatus': 'completed',
      },
    ]);
  });

  test('limits catalog count and JSON bytes while preserving relevance', () {
    final catalog = [
      for (var index = 0; index < maxMusicContextTracks + 8; index++)
        _song(
          id: index + 1,
          title: 'Track $index',
          genre: index == maxMusicContextTracks + 7 ? 'Bossa Nova' : 'House',
        ),
    ];
    final first = selectMusicLibraryContext(
      songs: catalog,
      request: 'Bossa Nova',
    );
    final second = selectMusicLibraryContext(
      songs: catalog,
      request: 'Bossa Nova',
    );
    final decoded = jsonDecode(first.json) as Map<String, dynamic>;

    expect(first.json, second.json);
    expect(first.songs.length, maxMusicContextTracks);
    expect((decoded['songs'] as List).length, maxMusicContextTracks);
    expect(decoded['songs'].first['genre'], 'Bossa Nova');

    final oversized = _song(
      id: 1000,
      title: 'A' * (maxMusicContextJsonBytes + 100),
    );
    final byteLimited = selectMusicLibraryContext(
      songs: [
        oversized,
        _song(id: 1001, title: 'Valid Track'),
      ],
      request: 'Valid Track',
    );
    expect(
      utf8.encode(byteLimited.json).length,
      lessThanOrEqualTo(maxMusicContextJsonBytes),
    );
    expect(() => jsonDecode(byteLimited.json), returnsNormally);
    expect(_contextSongs(byteLimited.json), ['Valid Track']);
  });

  testWidgets('library query errors stay friendly and can be retried', (
    tester,
  ) async {
    final provider = _CapturingProvider();
    var attempts = 0;
    final repository = SongRepository(
      loadAsset: (_) async {
        attempts++;
        if (attempts == 1) throw StateError('sqlite:///private/path.db');
        return '[]';
      },
      loadImportedSongs: () async => [],
    );
    await _pumpAssistant(tester, provider: provider, repository: repository);

    await _send(tester, 'Recomende uma faixa');
    expect(
      find.text('Não foi possível consultar a biblioteca. Tente novamente.'),
      findsOneWidget,
    );
    expect(find.textContaining('private/path.db'), findsNothing);

    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(provider.libraryContexts.single, isNotNull);
  });

  testWidgets(
    'injected providers stay caller-owned and replacements are used',
    (tester) async {
      final firstProvider = _CapturingProvider();
      final secondProvider = _CapturingProvider();
      const widgetKey = ValueKey('assistant');

      await _pumpAssistant(
        tester,
        provider: firstProvider,
        repository: _repository(() => []),
        key: widgetKey,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            extensions: [MixGoPalette.forBrightness(Brightness.dark)],
          ),
          home: AssistantScreen(
            key: widgetKey,
            provider: secondProvider,
            songRepository: _repository(() => []),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _send(tester, 'O que é BPM?');
      expect(firstProvider.disposed, isFalse);
      expect(secondProvider.messages, ['O que é BPM?']);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(secondProvider.disposed, isFalse);
    },
  );
}

MusicRequestIntent _intent(String text, MusicRecommendationMemory memory) =>
    classifyMusicRequest(
      text,
      hasPreviousRecommendation: memory.hasPreviousRecommendation,
    );

List<String> _contextSongs(String? json) {
  if (json == null) return const [];
  final decoded = jsonDecode(json) as Map<String, dynamic>;
  return (decoded['songs'] as List)
      .cast<Map<String, dynamic>>()
      .map((song) => song['title'] as String? ?? '')
      .toList();
}

Future<void> _pumpAssistant(
  WidgetTester tester, {
  required AiChatProvider provider,
  required SongRepository repository,
  Key? key,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        extensions: [MixGoPalette.forBrightness(Brightness.dark)],
      ),
      home: AssistantScreen(
        key: key,
        provider: provider,
        songRepository: repository,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _send(WidgetTester tester, String message) async {
  await tester.enterText(find.byType(TextField), message);
  await tester.tap(find.byTooltip('Enviar mensagem'));
  await tester.pumpAndSettle();
}

SongRepository _repository(List<Song> Function() importedSongs) =>
    SongRepository(
      loadAsset: (_) async => '[]',
      loadImportedSongs: () async => importedSongs(),
    );

Song _song({
  required int id,
  required String title,
  String artist = 'DJ Collab',
  int bpm = 124,
  String genre = 'House',
  String key = '4A',
  int energy = 8,
}) => Song(
  id: id,
  title: title,
  artist: artist,
  duration: '3:45',
  bpm: bpm,
  genre: genre,
  key: key,
  energy: energy,
  audioUrl: 'mixgo-import://${id.abs()}',
);

class _CapturingProvider implements AiChatProvider {
  _CapturingProvider({this.responses = const []});

  final List<String> responses;
  final List<String?> libraryContexts = [];
  final List<String> messages = [];
  bool disposed = false;
  var _responseIndex = 0;

  @override
  Future<String> generateResponse({
    required String message,
    required List<AiChatMessage> history,
    String? libraryJson,
  }) async {
    libraryContexts.add(libraryJson);
    messages.add(message);
    if (_responseIndex < responses.length) {
      return responses[_responseIndex++];
    }
    if (libraryJson == null) return 'Resposta normal.';
    final tracks =
        (jsonDecode(libraryJson) as Map<String, dynamic>)['songs'] as List;
    if (tracks.isEmpty) return 'Não encontrei faixas na biblioteca.';
    final title = (tracks.first as Map<String, dynamic>)['title'];
    return 'Sugiro $title.';
  }

  @override
  void dispose() {
    disposed = true;
  }
}
