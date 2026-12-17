import 'dart:convert';

import '../models/song.dart';

const maxMusicContextTracks = 40;
const maxMusicContextJsonBytes = 12000;

enum MusicRequestKind {
  ordinary,
  newRecommendation,
  moreOptions,
  referencePrevious,
}

class MusicRequestIntent {
  const MusicRequestIntent(this.kind, {this.referenceOrdinal});

  final MusicRequestKind kind;
  final int? referenceOrdinal;
}

MusicRequestIntent classifyMusicRequest(
  String message, {
  required bool hasPreviousRecommendation,
}) {
  final text = normalizeMusicText(message);
  const newRecommendationTerms = [
    'recomend',
    'recommend',
    'suger',
    'sugir',
    'suggest',
    'indica',
    'indique',
    'qual musica para',
    'qual musica tocar',
    'qual faixa tocar',
    'o que tocar',
    'que tocar',
    'o que eu toco',
    'quero ouvir',
    'monte uma playlist',
    'crie uma playlist',
    'faca uma playlist',
    'mais energia',
    'aumentar energia',
    'algo brasileiro',
    'transicao harmonica',
    'transition',
    'importad',
    'importei',
    'biblioteca',
    'catalogo',
    'quais musicas',
    'quais faixas',
    'minhas musicas',
    'minhas faixas',
    'musicas disponiveis',
    'faixas disponiveis',
    'que musicas',
    'que faixas',
    'tem na biblioteca',
    'no meu catalogo',
    'qual o bpm da',
    'qual bpm da',
    'qual a energia da',
    'analise a faixa',
    'analise a musica',
    'identifique',
  ];
  if (newRecommendationTerms.any(text.contains)) {
    return const MusicRequestIntent(MusicRequestKind.newRecommendation);
  }

  if (hasPreviousRecommendation) {
    const alternativesTerms = [
      'mais opc',
      'outra opc',
      'outras opc',
      'mais alternativa',
      'outra alternativa',
      'mais sugest',
      'mais uma',
      'outra faixa',
      'outra musica',
      'mais musicas',
      'mais faixas',
      'more option',
      'another option',
      'other option',
      'more song',
      'other song',
      'another track',
    ];
    if (alternativesTerms.any(text.contains)) {
      return const MusicRequestIntent(MusicRequestKind.moreOptions);
    }

    final referenceOrdinal = _referenceOrdinal(text);
    if (referenceOrdinal != null) {
      return MusicRequestIntent(
        MusicRequestKind.referencePrevious,
        referenceOrdinal: referenceOrdinal,
      );
    }

    const referenceTerms = [
      'combina',
      'encaixa',
      'parecid',
      'similar',
      'semelhant',
      'essa',
      'esse',
      'aquela',
      'aquele',
      'dessa',
      'desse',
      'that one',
      'with it',
      'second song',
      'third song',
      'first song',
      'similar to that',
      'pairs with that',
      'goes with that',
    ];
    if (referenceTerms.any(text.contains)) {
      return const MusicRequestIntent(MusicRequestKind.referencePrevious);
    }
  }

  const standalonePairingTerms = ['combina com', 'parecida com'];
  if (standalonePairingTerms.any(text.contains)) {
    return const MusicRequestIntent(MusicRequestKind.newRecommendation);
  }

  return const MusicRequestIntent(MusicRequestKind.ordinary);
}

int? _referenceOrdinal(String text) {
  const ordinalWords = {
    'primeira': 1,
    'primeiro': 1,
    'segunda': 2,
    'segundo': 2,
    'terceira': 3,
    'terceiro': 3,
    'quarta': 4,
    'quarto': 4,
    'first': 1,
    'second': 2,
    'third': 3,
    'fourth': 4,
  };
  for (final entry in ordinalWords.entries) {
    if (text.contains(entry.key)) return entry.value;
  }
  return null;
}

String normalizeMusicText(String text) {
  var normalized = text.toLowerCase();
  const replacements = {
    'á': 'a',
    'à': 'a',
    'ã': 'a',
    'â': 'a',
    'ä': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'í': 'i',
    'ì': 'i',
    'î': 'i',
    'ï': 'i',
    'ó': 'o',
    'ò': 'o',
    'õ': 'o',
    'ô': 'o',
    'ö': 'o',
    'ú': 'u',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
  };
  for (final entry in replacements.entries) {
    normalized = normalized.replaceAll(entry.key, entry.value);
  }
  return normalized;
}

class MusicLibrarySelection {
  const MusicLibrarySelection({required this.songs, required this.json});

  final List<Song> songs;
  final String json;
}

MusicLibrarySelection selectMusicLibraryContext({
  required Iterable<Song> songs,
  required String request,
  Iterable<int> requiredTrackIds = const [],
  Iterable<int> recentlyMentionedTrackIds = const [],
  Iterable<int> excludedTrackIds = const [],
}) {
  final candidates = <Song>[];
  final seen = <String>{};
  for (final song in songs) {
    final data = _songData(song);
    if (data.isEmpty) continue;
    final key = song.id == 0
        ? '${data['title'] ?? ''}|${data['artist'] ?? ''}'
        : 'id:${song.id}';
    if (seen.add(key)) candidates.add(song);
  }

  final byId = {
    for (final song in candidates)
      if (song.id != 0) song.id: song,
  };
  final excludedIds = excludedTrackIds.toSet();
  final pinned = <Song>[];
  for (final id in requiredTrackIds) {
    final song = byId[id];
    if (song != null && !pinned.contains(song)) pinned.add(song);
  }
  final pinnedIds = pinned.map((song) => song.id).toSet();
  final ranked = candidates
      .where(
        (song) =>
            !pinnedIds.contains(song.id) && !excludedIds.contains(song.id),
      )
      .toList();
  final varied = _rankWithVariety(ranked, request);
  final ordered = [...pinned, ...varied];

  final selected = <Song>[];
  String encode() {
    final selectedIds = selected
        .map((song) => song.id)
        .where((id) => id != 0)
        .toSet();
    return jsonEncode({
      'songs': selected.map(_songData).toList(),
      'recentlyMentionedTrackIds': recentlyMentionedTrackIds
          .where(selectedIds.contains)
          .toSet()
          .toList(),
    });
  }

  for (final song in ordered) {
    if (selected.length >= maxMusicContextTracks) break;
    selected.add(song);
    if (utf8.encode(encode()).length > maxMusicContextJsonBytes) {
      selected.removeLast();
    }
  }

  return MusicLibrarySelection(
    songs: List.unmodifiable(selected),
    json: encode(),
  );
}

List<Song> _rankWithVariety(List<Song> songs, String request) {
  final query = normalizeMusicText(request);
  final ranked =
      [
        for (final song in songs)
          (song: song, score: _relevanceScore(song, query)),
      ]..sort((a, b) {
        final score = b.score.compareTo(a.score);
        if (score != 0) return score;
        final title = normalizeMusicText(a.song.title)
            .compareTo(normalizeMusicText(b.song.title));
        return title != 0 ? title : a.song.id.compareTo(b.song.id);
      });

  final genreGroups = <String, List<Song>>{};
  for (final item in ranked) {
    final genre = item.song.availableMetadata.contains('genre')
        ? _usableText(item.song.genre)
        : null;
    final key = genre == null || genre.toLowerCase() == 'importada'
        ? 'artist:${_usableArtist(item.song.artist)?.toLowerCase() ?? item.song.id}'
        : 'genre:${normalizeMusicText(genre)}';
    genreGroups.putIfAbsent(key, () => []).add(item.song);
  }

  final result = <Song>[];
  while (genreGroups.values.any((group) => group.isNotEmpty)) {
    for (final group in genreGroups.values) {
      if (group.isNotEmpty) result.add(group.removeAt(0));
    }
  }
  return result;
}

int _relevanceScore(Song song, String query) {
  final searchable = normalizeMusicText(
    '${song.title} ${song.artist} ${song.genre}',
  );
  final words = query
      .split(RegExp(r'[^a-z0-9]+'))
      .where((word) => word.length > 2)
      .toSet();
  var score = words.where(searchable.contains).length * 10;
  if ((query.contains('energ') ||
          query.contains('animad') ||
          query.contains('festa')) &&
      song.availableMetadata.contains('energy')) {
    score += song.energy * 2;
  }
  if ((query.contains('calm') ||
          query.contains('relax') ||
          query.contains('chill')) &&
      song.availableMetadata.contains('energy')) {
    score += 12 - song.energy.clamp(0, 10).toInt();
  }
  final requestedBpm = int.tryParse(
    RegExp(r'\b[0-9]{2,3}\b').firstMatch(query)?.group(0) ?? '',
  );
  if (requestedBpm != null &&
      song.availableMetadata.contains('bpm') &&
      song.bpm > 0) {
    score += (100 - (requestedBpm - song.bpm).abs()).clamp(0, 100);
  }
  return score;
}

Map<String, Object> _songData(Song song) {
  final data = <String, Object>{};

  final title = song.availableMetadata.contains('title')
      ? _usableText(song.title)
      : null;
  final artist = song.availableMetadata.contains('artist')
      ? _usableArtist(song.artist)
      : null;
  if (title != null) data['title'] = title;
  if (title != null) data['titleSource'] = song.sourceFor('title');
  if (artist != null) {
    data['artist'] = artist;
    data['artistSource'] = song.sourceFor('artist');
  }

  if (song.availableMetadata.contains('bpm') &&
      song.bpm >= 40 &&
      song.bpm <= 240) {
    data['bpm'] = song.bpm;
  }
  if (song.availableMetadata.contains('bpm') &&
      song.sourceFor('bpm') != 'unknown') {
    data['bpmSource'] = song.sourceFor('bpm');
    if (song.bpmConfidence != null) {
      data['bpmConfidence'] = song.bpmConfidence!;
    }
  }

  final genre = song.availableMetadata.contains('genre')
      ? _usableText(song.genre)
      : null;
  if (genre != null && genre.toLowerCase() != 'importada') {
    data['genre'] = genre;
    data['genreSource'] = song.sourceFor('genre');
  }

  if (song.availableMetadata.contains('key')) {
    final key = song.key.trim().toUpperCase();
    if (RegExp(r'^(?:[1-9]|1[0-2])[AB]$').hasMatch(key) ||
        RegExp(r'^[A-G](?:#|B)?(?:MIN|MAJ|M)?$').hasMatch(key)) {
      data['key'] = song.key.trim();
    }
  }

  if (song.availableMetadata.contains('energy') &&
      song.energy >= 1 &&
      song.energy <= 10) {
    data['energy'] = song.energy;
  }
  if (song.availableMetadata.contains('energy') &&
      song.sourceFor('energy') != 'unknown') {
    data['energySource'] = song.sourceFor('energy');
  }
  if (song.availableMetadata.contains('key') &&
      song.sourceFor('key') != 'unknown') {
    data['keySource'] = song.sourceFor('key');
  }
  if (song.album?.trim().isNotEmpty == true &&
      song.sourceFor('album') != 'unknown') {
    data['album'] = song.album!.trim();
  }
  if (song.durationSeconds case final seconds? when seconds > 0) {
    data['durationSeconds'] = seconds;
    data['durationSource'] = song.sourceFor('durationSeconds');
  }
  if (song.trackNumber case final track? when track > 0) {
    data['trackNumber'] = track;
  }
  if (song.year case final year? when year > 0) {
    data['year'] = year;
  }

  if (title == null && artist == null) return {};
  if (song.id != 0) data['id'] = song.id;
  if (song.isImported) {
    data['origin'] = 'imported';
    if (song.fileName != null && song.fileName!.trim().isNotEmpty) {
      data['fileName'] = song.fileName!.trim();
    }
    data['analysisStatus'] = song.analysisStatus;
  } else if (song.analysisStatus != 'not_started') {
    data['analysisStatus'] = song.analysisStatus;
  }
  return data;
}

String? _usableArtist(String value) {
  final artist = _usableText(value);
  if (artist?.toLowerCase() == 'arquivo local') return null;
  return artist;
}

String? _usableText(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty ||
      const {
        '—',
        '-',
        '--',
        'n/a',
        'tbd',
        'unknown',
        'unknown track',
        'desconhecido',
        'sem nome',
        'sem titulo',
        'untitled',
        'untitled track',
        'none',
        'null',
      }.contains(normalizeMusicText(trimmed))) {
    return null;
  }
  return trimmed;
}

class MusicRecommendationMemory {
  static const _maxTurnsSinceRecommendation = 6;

  List<Song> _lastCatalog = const [];
  List<Song> _lastMentioned = const [];
  bool _hasPreviousRecommendation = false;
  var _turnsSinceRecommendation = 0;

  bool get hasPreviousRecommendation => _hasPreviousRecommendation;
  List<Song> get lastMentioned => List.unmodifiable(_lastMentioned);
  List<Song> get lastCatalog => List.unmodifiable(_lastCatalog);

  List<int> get recentlyMentionedTrackIds =>
      _lastMentioned.map((song) => song.id).where((id) => id != 0).toList();

  List<int> get excludedTrackIds => recentlyMentionedTrackIds;

  void advanceConversationTurn() {
    if (!_hasPreviousRecommendation) return;
    _turnsSinceRecommendation++;
    if (_turnsSinceRecommendation >= _maxTurnsSinceRecommendation) {
      _hasPreviousRecommendation = false;
      _lastCatalog = const [];
      _lastMentioned = const [];
      _turnsSinceRecommendation = 0;
    }
  }

  List<int> referenceIdsFor(MusicRequestIntent intent) {
    if (intent.referenceOrdinal case final ordinal?) {
      if (ordinal <= _lastMentioned.length) {
        final id = _lastMentioned[ordinal - 1].id;
        return id == 0 ? const [] : [id];
      }
      return const [];
    }
    if (_lastMentioned.isNotEmpty) return recentlyMentionedTrackIds;
    return _lastCatalog
        .take(8)
        .map((song) => song.id)
        .where((id) => id != 0)
        .toList();
  }

  void recordResponse({
    required MusicRequestIntent intent,
    required List<Song> availableSongs,
    required String response,
  }) {
    if (intent.kind == MusicRequestKind.newRecommendation) {
      _lastMentioned = const [];
    }
    _hasPreviousRecommendation = true;
    _turnsSinceRecommendation = 0;
    _lastCatalog = List.unmodifiable(availableSongs);

    final normalizedResponse = normalizeMusicText(response);
    final mentions = <(Song, int)>[];
    for (final song in availableSongs) {
      final title = _usableText(song.title);
      if (title == null || title.length < 2) continue;
      final position = normalizedResponse.indexOf(normalizeMusicText(title));
      if (position >= 0) mentions.add((song, position));
    }
    mentions.sort((a, b) {
      final position = a.$2.compareTo(b.$2);
      return position != 0 ? position : a.$1.id.compareTo(b.$1.id);
    });
    if (mentions.isNotEmpty) {
      _lastMentioned = List.unmodifiable(mentions.map((mention) => mention.$1));
    }
  }
}
