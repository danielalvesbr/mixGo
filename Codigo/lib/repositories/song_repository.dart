import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../models/song.dart';
import '../services/audio_metadata_extractor.dart';
import '../services/audio_storage/audio_storage.dart';
import '../sql_helper.dart';

typedef SongAssetLoader = Future<String> Function(String key);
typedef ImportedSongsLoader = Future<List<Song>> Function();
typedef SongAssetAudioValidator = Future<bool> Function(String assetPath);
typedef AudioFileWriter = Future<String?> Function({
  required String contentHash,
  required String extension,
  required Uint8List bytes,
});
typedef AudioFileExistenceChecker = Future<bool> Function(String audioPath);
typedef AudioFileReader = Future<Uint8List> Function(String audioPath);
typedef AudioFileDeleter = Future<void> Function(String audioPath);

class ImportAudioResult {
  const ImportAudioResult({required this.song, required this.isDuplicate});

  final Song song;
  final bool isDuplicate;
}

class SongRepository {
  SongRepository({
    SongAssetLoader? loadAsset,
    this._loadImportedSongs,
    Future<Database> Function()? databaseProvider,
    SongAssetAudioValidator? validateAssetAudio,
    AudioFileWriter? storeAudioFile,
    AudioFileExistenceChecker? audioFileExists,
    AudioFileReader? readAudioFile,
    AudioFileDeleter? deleteAudioFile,
  }) : _loadAsset = loadAsset ?? _loadRootAsset,
       _databaseProvider = databaseProvider ?? (() => SQLHelper.database),
       _assetAudioValidator = validateAssetAudio ?? _validateAssetAudio,
       _storeAudioFile = storeAudioFile ?? _defaultStoreAudioFile,
       _audioFileExists = audioFileExists ?? importedAudioFileExists,
       _readAudioFile = readAudioFile ?? readImportedAudioFile,
       _deleteAudioFile = deleteAudioFile ?? _defaultDeleteAudioFile;

  static const assetPath = 'assets/data/songs.json';
  static const _importedSongPrefix = 'mixgo-import://';

  final SongAssetLoader _loadAsset;
  final Future<Database> Function() _databaseProvider;
  final ImportedSongsLoader? _loadImportedSongs;
  final SongAssetAudioValidator _assetAudioValidator;
  final AudioFileWriter _storeAudioFile;
  final AudioFileExistenceChecker _audioFileExists;
  final AudioFileReader _readAudioFile;
  final AudioFileDeleter _deleteAudioFile;
  List<Song>? _cachedSongs;
  Future<List<Song>>? _pendingLoad;
  final Map<String, AudioMetadataResult> _assetMetadataCache = {};

  static Future<String?> _defaultStoreAudioFile({
    required String contentHash,
    required String extension,
    required Uint8List bytes,
  }) async {
    final baseDirectory = await SQLHelper.databaseDirectory();
    return saveImportedAudioFile(
      baseDirectory: baseDirectory,
      contentHash: contentHash,
      extension: extension,
      bytes: bytes,
    );
  }

  static Future<void> _defaultDeleteAudioFile(String audioPath) async {
    final baseDirectory = await SQLHelper.databaseDirectory();
    await deleteImportedAudioFile(
      baseDirectory: baseDirectory,
      audioPath: audioPath,
    );
  }

  static Future<String> _loadRootAsset(String key) =>
      rootBundle.loadString(key);

  static bool hasAudio(Song song) => song.audioUrl.isNotEmpty;

  Future<List<Song>> getAllSongs() async {
    final assetSongs = await _getAssetSongs();
    final savedSongs = await (_loadImportedSongs ?? _readImportedSongs)();
    final attachedTracks = {
      for (final song in savedSongs)
        if (song.id > 0) song.id: song,
    };
    final songs = <Song>[];
    for (final song in assetSongs) {
      final attached = attachedTracks[song.id];
      if (attached != null) {
        songs.add(_withSourceMetadata(song, attached));
      } else if (!hasAudio(song)) {
        songs.add(song);
      } else if (await _assetAudioValidator(song.audioUrl)) {
        songs.add(await _enrichAssetSong(song));
      }
    }
    songs.addAll(savedSongs.where((song) => song.id < 0 && hasAudio(song)));
    return List<Song>.unmodifiable(songs);
  }

  Future<Song> _enrichAssetSong(Song song) async {
    if (song.hasMetadata('durationSeconds') ||
        !song.audioUrl.startsWith('assets/')) {
      return song;
    }
    var extracted = _assetMetadataCache[song.audioUrl];
    if (extracted == null) {
      try {
        final data = await rootBundle.load(song.audioUrl);
        final bytes = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        extracted = AudioMetadataExtractor.extract(song.audioUrl, bytes);
        _assetMetadataCache[song.audioUrl] = extracted;
      } on FlutterError {
        return song;
      }
    }
    if (extracted.durationSeconds == null || extracted.durationSeconds! <= 0) {
      return song;
    }
    final sources = Map<String, String>.from(song.metadataSources);
    sources['durationSeconds'] = extracted.durationSource;
    final available = Set<String>.from(song.availableMetadata)
      ..add('durationSeconds');
    return Song(
      id: song.id,
      title: song.title,
      artist: song.artist,
      duration: _formatDuration(extracted.durationSeconds),
      bpm: song.bpm,
      genre: song.genre,
      key: song.key,
      energy: song.energy,
      audioUrl: song.audioUrl,
      availableMetadata: available,
      album: song.album,
      durationSeconds: extracted.durationSeconds,
      trackNumber: song.trackNumber,
      year: song.year,
      coverImage: song.coverImage,
      metadataSources: sources,
      analysisStatus: song.analysisStatus,
      bpmConfidence: song.bpmConfidence,
      fileName: song.fileName,
    );
  }

  Song _withSourceMetadata(Song source, Song? attached) {
    if (attached == null) return source;
    return Song(
      id: source.id,
      title: source.title,
      artist: source.artist,
      duration: source.duration,
      bpm: source.bpm,
      genre: source.genre,
      key: source.key,
      energy: source.energy,
      audioUrl: attached.audioUrl,
      availableMetadata: source.availableMetadata,
      album: source.album,
      durationSeconds: source.durationSeconds,
      trackNumber: source.trackNumber,
      year: source.year,
      coverImage: source.coverImage,
      metadataSources: source.metadataSources,
      analysisStatus: attached.analysisStatus,
      bpmConfidence: source.bpmConfidence,
    );
  }

  static Future<bool> _validateAssetAudio(String assetPath) async {
    try {
      final data = await rootBundle.load(assetPath);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      AudioMetadataExtractor.validate(assetPath, bytes);
      return true;
    } on FlutterError catch (error) {
      debugPrint('[LIBRARY] Asset de áudio indisponível: ${error.message}');
      return false;
    } on FormatException catch (error) {
      debugPrint('[LIBRARY] Asset de áudio inválido: ${error.message}');
      return false;
    }
  }

  Future<List<Song>> _getAssetSongs() async {
    final cachedSongs = _cachedSongs;
    if (cachedSongs != null) return cachedSongs;

    final pendingLoad = _pendingLoad;
    if (pendingLoad != null) return pendingLoad;

    final load = _readSongs();
    _pendingLoad = load;
    try {
      return await load;
    } finally {
      if (identical(_pendingLoad, load)) _pendingLoad = null;
    }
  }

  Future<Song> importAudio({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final result = await importAudioWithStatus(
      fileName: fileName,
      bytes: bytes,
    );
    return result.song;
  }

  Future<ImportAudioResult> importAudioWithStatus({
    required String fileName,
    required Uint8List bytes,
  }) async {
    AudioMetadataExtractor.validate(fileName, bytes);

    final normalizedFileName = path.basename(fileName.replaceAll('\\', '/'));
    final title = _filenameTitle(normalizedFileName);
    final contentHash = sha256.convert(bytes).toString();
    final database = await _databaseProvider();

    final existing = await database.query(
      SQLHelper.importedSongsTable,
      where: 'file_hash = ?',
      whereArgs: [contentHash],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      final row = existing.single;
      final existingAudioPath = row['audio_path'] as String?;
      if (existingAudioPath != null &&
          existingAudioPath.isNotEmpty &&
          !await _audioFileExists(existingAudioPath)) {
        final restoredPath = await _storeAudioFile(
          contentHash: contentHash,
          extension: path.extension(normalizedFileName),
          bytes: bytes,
        );
        if (restoredPath != null) {
          await database.update(
            SQLHelper.importedSongsTable,
            {'audio_path': restoredPath},
            where: 'id = ?',
            whereArgs: [row['id']],
          );
          return ImportAudioResult(
            song: _songFromRow({...row, 'audio_path': restoredPath}),
            isDuplicate: true,
          );
        }
      }
      return ImportAudioResult(song: _songFromRow(row), isDuplicate: true);
    }

    final legacyRows = await database.query(
      SQLHelper.importedSongsTable,
      where: 'file_hash IS NULL',
    );
    for (final row in legacyRows) {
      final storedBytes = row['audio_bytes'];
      if (storedBytes is! List<int> ||
          sha256.convert(storedBytes).toString() != contentHash) {
        continue;
      }
      await database.update(
        SQLHelper.importedSongsTable,
        {'file_hash': contentHash},
        where: 'id = ?',
        whereArgs: [row['id']],
      );
      return ImportAudioResult(
        song: _songFromRow({...row, 'file_hash': contentHash}),
        isDuplicate: true,
      );
    }

    final persistedAudioPath = await _storeAudioFile(
      contentHash: contentHash,
      extension: path.extension(normalizedFileName),
      bytes: bytes,
    );
    final storedBytesPayload = persistedAudioPath != null
        ? Uint8List(0)
        : bytes;

    final sources = {
      'title': 'filename',
      'artist': 'unknown',
      'album': 'unknown',
      'genre': 'unknown',
      'durationSeconds': 'unknown',
      'bpm': 'unknown',
      'energy': 'unknown',
      'key': 'unknown',
      'trackNumber': 'unknown',
      'year': 'unknown',
    };
    final databaseId = await database.insert(SQLHelper.importedSongsTable, {
      'title': title,
      'artist': '',
      'duration': '—',
      'bpm': 120,
      'genre': '',
      'song_key': '',
      'energy': 0,
      'file_name': normalizedFileName,
      'audio_bytes': storedBytesPayload,
      'audio_path': persistedAudioPath,
      'file_hash': contentHash,
      'metadata_sources': jsonEncode(sources),
      'analysis_status': 'pending',
    });

    return ImportAudioResult(
      song: Song(
        id: -databaseId,
        title: title,
        artist: '',
        duration: '—',
        bpm: 120,
        genre: '',
        key: '',
        energy: 0,
        audioUrl: '$_importedSongPrefix$databaseId',
        availableMetadata: const {'title'},
        metadataSources: sources,
        analysisStatus: 'pending',
        fileName: normalizedFileName,
      ),
      isDuplicate: false,
    );
  }

  Future<Song?> analyzeImportedSong(Song song) async {
    if (song.id >= 0 || !song.audioUrl.startsWith(_importedSongPrefix)) {
      return null;
    }
    final databaseId = -song.id;
    final database = await _databaseProvider();
    final rows = await database.query(
      SQLHelper.importedSongsTable,
      where: 'id = ?',
      whereArgs: [databaseId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    if (rows.single['analysis_status'] != 'pending') {
      return _songFromRow(rows.single);
    }

    final row = rows.single;
    final rawBytes = row['audio_bytes'];
    final audioPath = row['audio_path'] as String?;
    late final Uint8List bytes;
    if (rawBytes is List<int> && rawBytes.isNotEmpty) {
      bytes = Uint8List.fromList(rawBytes);
    } else if (audioPath != null &&
        audioPath.isNotEmpty &&
        await _audioFileExists(audioPath)) {
      bytes = await _readAudioFile(audioPath);
    } else {
      throw StateError('Os dados do arquivo de áudio estão inválidos.');
    }

    final analysis = await compute<Map<String, Object?>, AudioMetadataResult>(
      extractAudioMetadata,
      {'fileName': row['file_name']! as String, 'bytes': bytes},
      debugLabel: 'mixgo-audio-analysis',
    );
    final sources = {
      'title': analysis.titleSource,
      'artist': analysis.artistSource,
      'album': analysis.album == null ? 'unknown' : 'embedded',
      'genre': analysis.genre == null ? 'unknown' : 'embedded',
      'durationSeconds': analysis.durationSource,
      'bpm': analysis.bpmSource,
      'energy': analysis.energySource,
      'key': analysis.keySource,
      'trackNumber': analysis.trackNumber == null ? 'unknown' : 'embedded',
      'year': analysis.year == null ? 'unknown' : 'embedded',
    };
    final updated = {
      'title': analysis.title,
      'artist': analysis.artist ?? '',
      'album': analysis.album,
      'duration': _formatDuration(analysis.durationSeconds),
      'duration_seconds': analysis.durationSeconds,
      'track_number': analysis.trackNumber,
      'year': analysis.year,
      'bpm': analysis.bpm ?? 120,
      'bpm_confidence': analysis.bpmConfidence,
      'genre': analysis.genre ?? '',
      'song_key': analysis.key ?? '',
      'energy': analysis.energy ?? 0,
      'cover_image': analysis.coverImage,
      'metadata_sources': jsonEncode(sources),
      'analysis_status': analysis.analysisStatus,
    };
    final changed = await database.update(
      SQLHelper.importedSongsTable,
      updated,
      where: 'id = ? AND analysis_status = ?',
      whereArgs: [databaseId, 'pending'],
    );
    if (changed == 0) return null;

    final analyzedRows = await database.query(
      SQLHelper.importedSongsTable,
      where: 'id = ?',
      whereArgs: [databaseId],
      limit: 1,
    );
    return analyzedRows.isEmpty ? null : _songFromRow(analyzedRows.single);
  }

  Future<void> markAnalysisFailed(Song song) async {
    if (song.id >= 0) return;
    final database = await _databaseProvider();
    await database.update(
      SQLHelper.importedSongsTable,
      {'analysis_status': 'failed'},
      where: 'id = ? AND analysis_status = ?',
      whereArgs: [-song.id, 'pending'],
    );
  }

  Future<Song> attachAudioToSong({
    required Song song,
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (song.id <= 0 || song.audioUrl.isNotEmpty) {
      throw const FormatException(
        'Só é possível associar áudio a uma faixa sem arquivo.',
      );
    }
    AudioMetadataExtractor.validate(fileName, bytes);

    final database = await _databaseProvider();
    final values = {
      'title': song.title,
      'artist': song.artist,
      'duration': song.duration,
      'bpm': song.bpm,
      'genre': song.genre,
      'song_key': song.key,
      'energy': song.energy,
      'file_name': path.basename(fileName),
      'audio_bytes': bytes,
      'source_song_id': song.id,
      'album': song.album,
      'duration_seconds': song.durationSeconds,
      'track_number': song.trackNumber,
      'year': song.year,
      'metadata_sources': jsonEncode(song.metadataSources),
      'analysis_status': song.analysisStatus,
      'bpm_confidence': song.bpmConfidence,
      'cover_image': song.coverImage,
    };
    final existing = await database.query(
      SQLHelper.importedSongsTable,
      columns: ['id'],
      where: 'source_song_id = ?',
      whereArgs: [song.id],
      limit: 1,
    );
    final databaseId = existing.isEmpty
        ? await database.insert(SQLHelper.importedSongsTable, values)
        : existing.single['id']! as int;
    if (existing.isNotEmpty) {
      await database.update(
        SQLHelper.importedSongsTable,
        values,
        where: 'id = ?',
        whereArgs: [databaseId],
      );
    }

    return Song(
      id: song.id,
      title: song.title,
      artist: song.artist,
      duration: song.duration,
      bpm: song.bpm,
      genre: song.genre,
      key: song.key,
      energy: song.energy,
      audioUrl: '$_importedSongPrefix$databaseId',
      availableMetadata: song.availableMetadata,
      album: song.album,
      durationSeconds: song.durationSeconds,
      trackNumber: song.trackNumber,
      year: song.year,
      coverImage: song.coverImage,
      metadataSources: song.metadataSources,
      analysisStatus: song.analysisStatus,
      bpmConfidence: song.bpmConfidence,
    );
  }

  Future<Song?> updateSongMetadata(
    Song song, {
    String? title,
    String? artist,
    String? album,
    String? genre,
    int? bpm,
    String? key,
  }) async {
    if (song.id >= 0 || !song.audioUrl.startsWith(_importedSongPrefix)) {
      return null;
    }
    final databaseId = -song.id;
    final database = await _databaseProvider();
    final rows = await database.query(
      SQLHelper.importedSongsTable,
      where: 'id = ?',
      whereArgs: [databaseId],
      limit: 1,
    );
    if (rows.isEmpty) return null;

    final current = _songFromRow(rows.single);
    final sources = Map<String, String>.from(current.metadataSources);
    final updates = <String, Object?>{};

    if (title != null && title.trim().isNotEmpty) {
      updates['title'] = title.trim();
      sources['title'] = 'manual';
    }
    if (artist != null) {
      final clean = artist.trim();
      updates['artist'] = clean;
      sources['artist'] = clean.isEmpty ? 'unknown' : 'manual';
    }
    if (album != null) {
      final clean = album.trim();
      updates['album'] = clean.isEmpty ? null : clean;
      sources['album'] = clean.isEmpty ? 'unknown' : 'manual';
    }
    if (genre != null) {
      final clean = genre.trim();
      updates['genre'] = clean;
      sources['genre'] = clean.isEmpty ? 'unknown' : 'manual';
    }
    if (bpm != null && bpm >= 40 && bpm <= 240) {
      updates['bpm'] = bpm;
      updates['bpm_confidence'] = 1.0;
      sources['bpm'] = 'manual';
    }
    if (key != null) {
      final clean = key.trim();
      updates['song_key'] = clean;
      sources['key'] = clean.isEmpty ? 'unknown' : 'manual';
    }
    if (updates.isEmpty) return current;

    updates['metadata_sources'] = jsonEncode(sources);
    await database.update(
      SQLHelper.importedSongsTable,
      updates,
      where: 'id = ?',
      whereArgs: [databaseId],
    );
    final updatedRows = await database.query(
      SQLHelper.importedSongsTable,
      where: 'id = ?',
      whereArgs: [databaseId],
      limit: 1,
    );
    return updatedRows.isEmpty ? null : _songFromRow(updatedRows.single);
  }

  Future<bool> deleteSong(Song song) async {
    if (!song.audioUrl.startsWith(_importedSongPrefix)) return false;
    final databaseId = int.tryParse(
      song.audioUrl.substring(_importedSongPrefix.length),
    );
    if (databaseId == null || databaseId <= 0) {
      throw const FormatException('Referência de áudio importado inválida.');
    }
    if (song.id == 0 || (song.id < 0 && -song.id != databaseId)) {
      return false;
    }

    final database = await _databaseProvider();
    final rows = await database.query(
      SQLHelper.importedSongsTable,
      columns: ['id', 'source_song_id', 'file_name', 'file_hash', 'audio_path'],
      where: 'id = ?',
      whereArgs: [databaseId],
      limit: 1,
    );
    if (rows.isEmpty) return false;

    final row = rows.single;
    final sourceSongId = row['source_song_id'] as int?;
    if ((song.id > 0 && sourceSongId != song.id) ||
        (song.id < 0 && sourceSongId != null)) {
      return false;
    }

    final audioPath = row['audio_path'] as String?;
    Uint8List? audioBytesForRestore;
    var audioFileWasPresent = false;
    if (audioPath != null && audioPath.isNotEmpty) {
      audioFileWasPresent = await _audioFileExists(audioPath);
      if (audioFileWasPresent) {
        audioBytesForRestore = await _readAudioFile(audioPath);
        await _deleteAudioFile(audioPath);
        if (await _audioFileExists(audioPath)) {
          throw StateError('Não foi possível remover o arquivo de áudio.');
        }
      }
    }

    try {
      await database.transaction((transaction) async {
        final deleted = await transaction.delete(
          SQLHelper.importedSongsTable,
          where: 'id = ?',
          whereArgs: [databaseId],
        );
        if (deleted != 1) {
          throw StateError(
            'A faixa importada não foi encontrada para remoção.',
          );
        }
      });
    } catch (error, stackTrace) {
      if (audioFileWasPresent) {
        try {
          final fileName = row['file_name']! as String;
          final restoreBytes = audioBytesForRestore;
          if (restoreBytes == null) {
            throw StateError('Não foi possível ler o arquivo original.');
          }
          final fileHash =
              row['file_hash'] as String? ??
              sha256.convert(restoreBytes).toString();
          final restoredPath = await _storeAudioFile(
            contentHash: fileHash,
            extension: path.extension(fileName),
            bytes: restoreBytes,
          );
          if (restoredPath != audioPath) {
            throw StateError('Não foi possível restaurar o arquivo original.');
          }
        } catch (restoreError, restoreStackTrace) {
          Error.throwWithStackTrace(
            StateError(
              'A remoção do registro falhou e o arquivo não pôde ser '
              'restaurado (${restoreError.runtimeType}).',
            ),
            restoreStackTrace,
          );
        }
      }
      Error.throwWithStackTrace(error, stackTrace);
    }

    return true;
  }

  Future<Source> audioSourceFor(Song song) async {
    if (song.audioUrl.startsWith(_importedSongPrefix)) {
      final databaseId = int.tryParse(
        song.audioUrl.substring(_importedSongPrefix.length),
      );
      if (databaseId == null) {
        throw const FormatException('Referência de áudio importado inválida.');
      }

      final database = await _databaseProvider();
      final rows = await database.query(
        SQLHelper.importedSongsTable,
        columns: ['audio_bytes', 'audio_path', 'file_name'],
        where: 'id = ?',
        whereArgs: [databaseId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('O arquivo de áudio importado não foi encontrado.');
      }

      final row = rows.single;
      final fileName = row['file_name']! as String;
      final mimeType = _mimeTypeFor(fileName);
      final audioPath = row['audio_path'] as String?;
      if (audioPath != null && audioPath.isNotEmpty) {
        if (!await _audioFileExists(audioPath)) {
          throw StateError(
            'O arquivo de áudio importado não foi encontrado no armazenamento.',
          );
        }
        return DeviceFileSource(audioPath, mimeType: mimeType);
      }

      final rawBytes = row['audio_bytes'];
      if (rawBytes is! List<int> || rawBytes.isEmpty) {
        throw StateError('Os dados do arquivo de áudio estão inválidos.');
      }

      return BytesSource(Uint8List.fromList(rawBytes), mimeType: mimeType);
    }

    if (song.audioUrl.isEmpty) {
      throw StateError('Esta faixa não possui um arquivo de áudio associado.');
    }
    if (!song.audioUrl.startsWith('assets/')) {
      throw FormatException('Origem de áudio não suportada: ${song.audioUrl}');
    }

    return AssetSource(song.audioUrl.substring('assets/'.length));
  }

  Future<List<Song>> _readImportedSongs() async {
    final database = await _databaseProvider();
    final rows = await database.query(
      SQLHelper.importedSongsTable,
      columns: [
        'id',
        'title',
        'artist',
        'duration',
        'bpm',
        'genre',
        'song_key',
        'energy',
        'source_song_id',
        'file_name',
        'album',
        'duration_seconds',
        'track_number',
        'year',
        'metadata_sources',
        'analysis_status',
        'bpm_confidence',
        'cover_image',
        'audio_path',
        'length(audio_bytes) AS audio_size',
      ],
      where: 'length(audio_bytes) > 0 OR (audio_path IS NOT NULL AND length(audio_path) > 0)',
      orderBy: 'id',
    );
    return List<Song>.unmodifiable(rows.map(_songFromRow));
  }

  Song _songFromRow(Map<String, Object?> row) {
    final title = row['title']! as String;
    final artist = row['artist']! as String;
    final genre = row['genre']! as String;
    final bpm = row['bpm']! as int;
    final key = row['song_key']! as String;
    final energy = row['energy']! as int;
    final sourceSongId = row['source_song_id'] as int?;
    final rawSources = row['metadata_sources'];
    final sources = <String, String>{};
    if (rawSources is String && rawSources.isNotEmpty) {
      final decoded = jsonDecode(rawSources);
      if (decoded is Map) {
        for (final entry in decoded.entries) {
          if (entry.key is String && entry.value is String) {
            sources[entry.key as String] = entry.value as String;
          }
        }
      }
    }
    sources.putIfAbsent('title', () => 'filename');
    final durationSeconds = row['duration_seconds'] as int?;
    final availableMetadata = <String>{
      if (title.trim().isNotEmpty && sources['title'] != 'unknown') 'title',
      if (artist.trim().isNotEmpty &&
          artist.trim().toLowerCase() != 'arquivo local' &&
          sources['artist'] != null &&
          sources['artist'] != 'unknown')
        'artist',
      if (bpm >= 40 &&
          bpm <= 240 &&
          sources['bpm'] != null &&
          sources['bpm'] != 'unknown')
        'bpm',
      if (genre.trim().isNotEmpty &&
          genre.trim().toLowerCase() != 'importada' &&
          sources['genre'] != null &&
          sources['genre'] != 'unknown')
        'genre',
      if (key.trim().isNotEmpty &&
          sources['key'] != null &&
          sources['key'] != 'unknown')
        'key',
      if (energy >= 1 &&
          energy <= 10 &&
          sources['energy'] != null &&
          sources['energy'] != 'unknown')
        'energy',
      if (row['album'] is String &&
          (row['album']! as String).trim().isNotEmpty &&
          sources['album'] != 'unknown')
        'album',
      if (durationSeconds != null && durationSeconds > 0) 'durationSeconds',
      if (row['track_number'] is int) 'trackNumber',
      if (row['year'] is int) 'year',
    };
    final coverImage = row['cover_image'];
    final databaseId = row['id']! as int;
    return Song(
      id: sourceSongId ?? -databaseId,
      title: title,
      artist: artist,
      duration: durationSeconds == null
          ? (row['duration'] as String? ?? '—')
          : _formatDuration(durationSeconds),
      bpm: bpm,
      genre: genre,
      key: key,
      energy: energy,
      audioUrl: '$_importedSongPrefix$databaseId',
      availableMetadata: availableMetadata,
      album: row['album'] as String?,
      durationSeconds: durationSeconds,
      trackNumber: row['track_number'] as int?,
      year: row['year'] as int?,
      coverImage: coverImage is List<int>
          ? Uint8List.fromList(coverImage)
          : null,
      metadataSources: sources,
      analysisStatus: row['analysis_status'] as String? ?? 'pending',
      bpmConfidence: (row['bpm_confidence'] as num?)?.toDouble(),
      fileName: row['file_name'] as String?,
    );
  }

  static String _filenameTitle(String fileName) => path
      .basenameWithoutExtension(fileName)
      .replaceAll(RegExp(r'[_-]+'), ' ')
      .trim();

  static String _formatDuration(int? seconds) {
    if (seconds == null || seconds <= 0) return '—';
    final minutes = seconds ~/ 60;
    final remainingSeconds = seconds % 60;
    return '$minutes:${remainingSeconds.toString().padLeft(2, '0')}';
  }

  static String _mimeTypeFor(String fileName) =>
      switch (path.extension(fileName).toLowerCase()) {
        '.aac' => 'audio/aac',
        '.flac' => 'audio/flac',
        '.m4a' => 'audio/mp4',
        '.mp3' => 'audio/mpeg',
        '.ogg' => 'audio/ogg',
        '.wav' => 'audio/wav',
        _ => 'application/octet-stream',
      };

  Future<List<Song>> _readSongs() async {
    final jsonString = await _loadAsset(assetPath);
    final decoded = json.decode(jsonString);
    if (decoded is! List) {
      throw const FormatException('Expected a JSON array of songs.');
    }

    final songs = <Song>[];
    for (final item in decoded) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Expected each song to be a JSON object.');
      }
      songs.add(Song.fromJson(item));
    }

    final result = List<Song>.unmodifiable(songs);
    _cachedSongs = result;
    return result;
  }

  Future<List<Song>> searchSongs(String query) async {
    final songs = await getAllSongs();
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) return songs;

    return List<Song>.unmodifiable(
      songs.where((song) {
        return song.title.toLowerCase().contains(normalizedQuery) ||
            song.artist.toLowerCase().contains(normalizedQuery) ||
            song.genre.toLowerCase().contains(normalizedQuery) ||
            (song.album?.toLowerCase().contains(normalizedQuery) ?? false) ||
            (song.fileName?.toLowerCase().contains(normalizedQuery) ?? false);
      }),
    );
  }
}
