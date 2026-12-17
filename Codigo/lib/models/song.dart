import 'dart:convert';
import 'dart:typed_data';

class Song {
  static const metadataFields = {
    'title',
    'artist',
    'bpm',
    'genre',
    'key',
    'energy',
    'album',
    'durationSeconds',
    'trackNumber',
    'year',
  };

  final int id;
  final String title;
  final String artist;
  final String duration;
  final int bpm;
  final String genre;
  final String key;
  final int energy;
  final String audioUrl;
  final Set<String> availableMetadata;
  final String? album;
  final int? durationSeconds;
  final int? trackNumber;
  final int? year;
  final Uint8List? coverImage;
  final Map<String, String> metadataSources;
  final String analysisStatus;
  final double? bpmConfidence;
  final String? fileName;

  bool get isImported => id < 0 || audioUrl.startsWith('mixgo-import://');

  Song({
    required this.id,
    required this.title,
    required this.artist,
    required this.duration,
    required this.bpm,
    required this.genre,
    required this.key,
    required this.energy,
    required this.audioUrl,
    Set<String>? availableMetadata,
    this.album,
    this.durationSeconds,
    this.trackNumber,
    this.year,
    Uint8List? coverImage,
    Map<String, String>? metadataSources,
    this.analysisStatus = 'not_started',
    this.bpmConfidence,
    this.fileName,
  }) : availableMetadata = Set.unmodifiable(
         availableMetadata ?? metadataFields,
       ),
       coverImage = coverImage == null ? null : Uint8List.fromList(coverImage),
       metadataSources = Map.unmodifiable(
         metadataSources ??
             {
               for (final field in availableMetadata ?? metadataFields)
                 field: 'embedded',
             },
       );

  bool hasMetadata(String field) => availableMetadata.contains(field);

  String sourceFor(String field) => metadataSources[field] ?? 'unknown';

  factory Song.fromJson(Map<String, dynamic> json) {
    final metadataSources = <String, String>{};
    final rawSources = json['metadataSources'];
    if (rawSources is Map) {
      for (final entry in rawSources.entries) {
        if (entry.key is String && entry.value is String) {
          metadataSources[entry.key as String] = entry.value as String;
        }
      }
    }
    const topLevelSourceKeys = {
      'titleSource': 'title',
      'artistSource': 'artist',
      'albumSource': 'album',
      'genreSource': 'genre',
      'keySource': 'key',
      'bpmSource': 'bpm',
      'energySource': 'energy',
      'durationSource': 'durationSeconds',
    };
    for (final entry in topLevelSourceKeys.entries) {
      final raw = json[entry.key];
      if (raw is String && raw.isNotEmpty) {
        metadataSources.putIfAbsent(entry.value, () => raw);
      }
    }

    final rawDuration = json['duration'];
    final parsedDurationSeconds = json['durationSeconds'] is int
        ? json['durationSeconds'] as int
        : rawDuration is int
        ? rawDuration
        : null;
    final formattedDuration = rawDuration is String
        ? rawDuration
        : parsedDurationSeconds != null && parsedDurationSeconds > 0
        ? '${parsedDurationSeconds ~/ 60}:${(parsedDurationSeconds % 60).toString().padLeft(2, '0')}'
        : '—';

    final availableMetadata = <String>{};
    for (final field in const ['title', 'artist', 'genre', 'key', 'album']) {
      if (json[field] case final String value
          when value.trim().isNotEmpty && metadataSources[field] != 'unknown') {
        availableMetadata.add(field);
      }
    }
    for (final field in const [
      'bpm',
      'energy',
      'durationSeconds',
      'trackNumber',
      'year',
    ]) {
      final value = field == 'durationSeconds'
          ? parsedDurationSeconds
          : json[field];
      if (value is int && metadataSources[field] != 'unknown') {
        availableMetadata.add(field);
      }
    }
    for (final field in availableMetadata) {
      metadataSources.putIfAbsent(field, () => 'embedded');
    }

    final rawCover = json['coverImage'];
    final coverImage = rawCover is String
        ? base64Decode(rawCover)
        : rawCover is List<int>
        ? Uint8List.fromList(rawCover)
        : null;

    final resolvedAudioUrl = json['audioUrl'] as String? ??
        json['audioPath'] as String? ??
        '';
    final rawId = json['id'];
    final resolvedId = rawId is int
        ? rawId
        : rawId is String
        ? int.tryParse(rawId) ?? 0
        : 0;

    return Song(
      id: resolvedId,
      title: json['title'] is String ? json['title'] as String : '',
      artist: json['artist'] is String ? json['artist'] as String : '',
      duration: formattedDuration,
      bpm: json['bpm'] is int ? json['bpm'] as int : 120,
      genre: json['genre'] is String ? json['genre'] as String : '',
      key: json['key'] is String ? json['key'] as String : '',
      energy: json['energy'] is int ? json['energy'] as int : 0,
      audioUrl: resolvedAudioUrl,
      availableMetadata: availableMetadata,
      album: json['album'] as String?,
      durationSeconds: parsedDurationSeconds,
      trackNumber: json['trackNumber'] as int?,
      year: json['year'] as int?,
      coverImage: coverImage,
      metadataSources: metadataSources,
      analysisStatus: json['analysisStatus'] as String? ?? 'not_started',
      bpmConfidence: (json['bpmConfidence'] as num?)?.toDouble(),
      fileName: json['fileName'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'artist': artist,
      'duration': duration,
      if (hasMetadata('bpm')) 'bpm': bpm,
      'genre': genre,
      'key': key,
      if (hasMetadata('energy')) 'energy': energy,
      'audioUrl': audioUrl,
      if (isImported) 'origin': 'imported',
      if (fileName != null) 'fileName': fileName,
      if (album != null) 'album': album,
      if (durationSeconds != null) 'durationSeconds': durationSeconds,
      if (trackNumber != null) 'trackNumber': trackNumber,
      if (year != null) 'year': year,
      if (coverImage != null) 'coverImage': base64Encode(coverImage!),
      'metadataSources': metadataSources,
      'analysisStatus': analysisStatus,
      if (bpmConfidence != null) 'bpmConfidence': bpmConfidence,
    };
  }
}
