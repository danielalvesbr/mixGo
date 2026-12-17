import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/song.dart';
import '../repositories/song_repository.dart';
import '../services/audio_metadata_extractor.dart';
import '../theme/mixgo_theme.dart';
import '../widgets/mixgo_bottom_nav.dart';
import '../widgets/monetization_widgets.dart';

import 'ai_login_required_screen.dart';
import 'controller_beta_screen.dart';
import 'login_screen.dart';
import 'settings_screen.dart';

typedef AudioFilePicker = Future<PlatformFile?> Function();

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    this.deckAlvo,
    this.repository,
    this.isFull = false,
    this.onController,
    this.onAssistant,
    this.pickAudioFile,
  });

  static const routeName = '/library';

  final String? deckAlvo;
  final SongRepository? repository;
  final bool isFull;
  final VoidCallback? onController;
  final VoidCallback? onAssistant;
  final AudioFilePicker? pickAudioFile;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final _searchController = TextEditingController();

  late final SongRepository _songRepository;

  List<Song> _allSongs = const [];
  List<Song> _filteredSongs = const [];

  bool _isLoading = true;
  bool _isImporting = false;
  Object? _loadError;
  final _analyzingSongIds = <int>{};

  @override
  void initState() {
    super.initState();

    _songRepository = widget.repository ?? SongRepository();

    _loadSongs();
  }

  Future<void> _loadSongs({bool showLoading = true}) async {
    if (showLoading) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }

    try {
      final songs = await _songRepository.getAllSongs();

      if (!mounted) return;

      setState(() {
        _allSongs = songs;
        _filteredSongs = _applySearch(songs, _searchController.text);
        _isLoading = false;
      });
      for (final song in songs) {
        if (song.analysisStatus == 'pending') {
          _startAudioAnalysis(song);
        }
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loadError = error;
        _isLoading = false;
      });
    }
  }

  List<Song> _applySearch(List<Song> songs, String query) {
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

  Future<void> _filterSongs(String query) async {
    try {
      final songs = await _songRepository.searchSongs(query);

      if (!mounted) return;

      setState(() {
        _filteredSongs = songs;
        _loadError = null;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loadError = error;
        _isLoading = false;
      });
    }
  }

  Future<void> _importAudio() async {
    if (_isImporting) return;
    setState(() => _isImporting = true);
    try {
      final file = await _pickAudioFile();
      if (file == null) return;
      final bytes = await file.readAsBytes();

      final result = await _songRepository.importAudioWithStatus(
        fileName: file.name,
        bytes: bytes,
      );
      if (!mounted) return;
      await _loadSongs();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              result.isDuplicate
                  ? '"${result.song.title}" já está na biblioteca.'
                  : '"${result.song.title}" foi adicionada.',
            ),
          ),
        );
    } on FormatException catch (error) {
      if (!mounted) return;
      debugPrint('[LIBRARY] Formato ou áudio inválido: ${error.message}');
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    } catch (error) {
      if (!mounted) return;
      debugPrint('[LIBRARY] Falha ao importar áudio: ${error.runtimeType}');
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível salvar ou importar o arquivo de áudio.',
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  Future<PlatformFile?> _pickAudioFile() =>
      (widget.pickAudioFile ?? _defaultAudioFilePicker)();

  static Future<PlatformFile?> _defaultAudioFilePicker() => FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: AudioMetadataExtractor.supportedExtensions
        .map((extension) => extension.substring(1))
        .toList(),
  );

  void _startAudioAnalysis(Song song) {
    if (song.id >= 0 || !_analyzingSongIds.add(song.id)) return;
    unawaited(_analyzeAudio(song));
  }

  Future<void> _analyzeAudio(Song song) async {
    try {
      await _songRepository.analyzeImportedSong(song);
      if (mounted) await _loadSongs(showLoading: false);
    } catch (error) {
      debugPrint('[LIBRARY] Falha na análise de áudio: ${error.runtimeType}');
      try {
        await _songRepository.markAnalysisFailed(song);
        if (mounted) await _loadSongs(showLoading: false);
      } catch (persistError) {
        debugPrint(
          '[LIBRARY] Falha ao registrar análise incompleta: '
          '${persistError.runtimeType}',
        );
      }
    } finally {
      _analyzingSongIds.remove(song.id);
    }
  }

  Future<void> _selectSong(Song song) async {
    var selectedSong = song;
    if (!SongRepository.hasAudio(song)) {
      if (_isImporting) return;
      setState(() => _isImporting = true);
      try {
        final file = await _pickAudioFile();
        if (!mounted || file == null) return;
        selectedSong = await _songRepository.attachAudioToSong(
          song: song,
          fileName: file.name,
          bytes: await file.readAsBytes(),
        );
        if (!mounted) return;
        await _loadSongs();
      } catch (error) {
        if (!mounted) return;
        debugPrint('[LIBRARY] Falha ao associar áudio: ${error.runtimeType}');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível associar o áudio à faixa.'),
          ),
        );
        return;
      } finally {
        if (mounted) setState(() => _isImporting = false);
      }
    }

    if (!mounted) return;
    if (widget.deckAlvo != null) {
      Navigator.pop<Song>(context, selectedSong);

      return;
    }

    final navigator = Navigator.of(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: MixGoPalette.of(context).surface,
      builder: (sheetContext) {
        return SafeArea(
          child: Wrap(
            children: [
              for (final deck in const ['Deck A', 'Deck B'])
                ListTile(
                  leading: const Icon(Icons.album_outlined),
                  title: Text('Carregar "${selectedSong.title}" no $deck'),
                  onTap: () {
                    Navigator.pop(sheetContext);

                    navigator.pop<Map<String, Object>>({
                      'song': selectedSong,
                      'deck': deck,
                    });
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _editSongMetadata(Song song) async {
    final titleController = TextEditingController(text: song.title);
    final artistController = TextEditingController(text: song.artist);
    final albumController = TextEditingController(text: song.album ?? '');
    final genreController = TextEditingController(text: song.genre);
    final bpmController = TextEditingController(
      text: song.hasMetadata('bpm') ? '${song.bpm}' : '',
    );
    final keyController = TextEditingController(
      text: song.hasMetadata('key') ? song.key : '',
    );

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Editar metadados'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(labelText: 'Título'),
              ),
              TextField(
                controller: artistController,
                decoration: const InputDecoration(labelText: 'Artista'),
              ),
              TextField(
                controller: albumController,
                decoration: const InputDecoration(labelText: 'Álbum'),
              ),
              TextField(
                controller: genreController,
                decoration: const InputDecoration(labelText: 'Gênero'),
              ),
              TextField(
                controller: bpmController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'BPM (40-240)'),
              ),
              TextField(
                controller: keyController,
                decoration: const InputDecoration(labelText: 'Tonalidade'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );

    final nextTitle = titleController.text;
    final nextArtist = artistController.text;
    final nextAlbum = albumController.text;
    final nextGenre = genreController.text;
    final nextBpm = int.tryParse(bpmController.text.trim());
    final nextKey = keyController.text;

    titleController.dispose();
    artistController.dispose();
    albumController.dispose();
    genreController.dispose();
    bpmController.dispose();
    keyController.dispose();

    if (saved != true || !mounted) return;
    await _songRepository.updateSongMetadata(
      song,
      title: nextTitle,
      artist: nextArtist,
      album: nextAlbum,
      genre: nextGenre,
      bpm: nextBpm,
      key: nextKey,
    );
    if (!mounted) return;
    await _loadSongs(showLoading: false);
  }

  Future<void> _deleteSong(Song song) async {
    final isLinkedSeed = song.id > 0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remover música'),
        content: Text(
          isLinkedSeed
              ? 'O áudio associado será removido. A faixa original continuará '
                    'na biblioteca, sem áudio.'
              : 'A faixa importada e seu arquivo de áudio serão removidos '
                    'permanentemente.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final deleted = await _songRepository.deleteSong(song);
      if (!mounted) return;
      await _loadSongs(showLoading: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            deleted
                ? (isLinkedSeed
                      ? 'O áudio foi removido da faixa.'
                      : 'A faixa importada foi removida.')
                : 'A faixa já não está na biblioteca.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      debugPrint('[LIBRARY] Falha ao remover faixa: ${error.runtimeType}');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível remover a faixa.')),
      );
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Column(
          children: [
            _LibraryHeader(isFull: widget.isFull),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SearchField(
                      controller: _searchController,
                      onChanged: _filterSongs,
                    ),
                    const SizedBox(height: 8),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Text(
                          'Minha Coleção',
                          style: TextStyle(
                            color: palette.text,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: _isImporting ? null : _importAudio,
                          icon: _isImporting
                              ? const SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.5,
                                  ),
                                )
                              : const Icon(Icons.audio_file_outlined, size: 14),
                          label: Text(_isImporting ? 'Importando' : 'Importar'),
                          style: TextButton.styleFrom(
                            foregroundColor: widget.isFull
                                ? palette.purple
                                : palette.green,
                            textStyle: const TextStyle(fontSize: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: const Size(0, 28),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    if (_isLoading)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_loadError != null)
                      _LibraryLoadError(error: _loadError!, onRetry: _loadSongs)
                    else if (_filteredSongs.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          _allSongs.isEmpty
                              ? 'Nenhuma música disponível.'
                              : 'Nenhuma música encontrada.',
                          style: TextStyle(
                            color: palette.secondaryText,
                            fontSize: 8,
                          ),
                        ),
                      )
                    else
                      ..._filteredSongs.map(
                        (song) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: _LibraryTrack(
                            title: song.title,
                            artist: song.artist.isEmpty
                                ? 'Artista não informado'
                                : song.artist,
                            bpm: song.hasMetadata('bpm')
                                ? '${song.bpm} BPM · ${_sourceLabel(song.sourceFor('bpm'))}'
                                : '-- BPM',
                            details: _songDetails(song),
                            artworkBytes: song.coverImage,
                            color: widget.isFull
                                ? palette.purple
                                : palette.green,
                            isPro: false,
                            onTap: () => _selectSong(song),
                            onEdit: song.isImported
                                ? () => _editSongMetadata(song)
                                : null,
                            onDelete: song.isImported
                                ? () => _deleteSong(song)
                                : null,
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                    _SignupBanner(
                      onPressed: () =>
                          Navigator.pushNamed(context, LoginScreen.routeName),
                    ),
                    const AdBanner(),
                  ],
                ),
              ),
            ),
            MixGoBottomNav(
              selected: MixGoNavItem.library,
              selectedColor: palette.red,
              onController:
                  widget.onController ??
                  () => Navigator.pushReplacementNamed(
                    context,
                    ControllerBetaScreen.routeName,
                  ),
              onAssistant:
                  widget.onAssistant ??
                  () => Navigator.pushNamed(
                    context,
                    AiLoginRequiredScreen.routeName,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  String _songDetails(Song song) {
    final details = <String>[];
    if (song.sourceFor('title') == 'filename') {
      details.add('Título provisório');
    }
    if (song.album?.isNotEmpty == true) details.add(song.album!);
    if (song.durationSeconds != null) {
      details.add(song.duration);
    }
    if (song.genre.isNotEmpty) details.add(song.genre);
    if (song.hasMetadata('key')) details.add(song.key);
    if (song.hasMetadata('energy')) {
      details.add(
        '${song.energy}/10${song.sourceFor('energy') == 'estimated' ? ' estimada' : ''}',
      );
    }
    if (song.analysisStatus == 'pending') {
      details.add('Analisando áudio');
    } else if (song.analysisStatus == 'unsupported') {
      details.add('Análise de BPM/energia indisponível neste formato');
    } else if (song.analysisStatus == 'failed') {
      details.add('Análise de áudio indisponível');
    }
    return details.join(' · ');
  }

  String _sourceLabel(String source) => switch (source) {
    'estimated' => 'estimado',
    'manual' => 'informado',
    _ => 'do arquivo',
  };
}

class _LibraryHeader extends StatelessWidget {
  const _LibraryHeader({required this.isFull});

  final bool isFull;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);

    return SizedBox(
      height: 46,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Mix ',
                    style: TextStyle(
                      color: palette.text,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  TextSpan(
                    text: 'Go',
                    style: TextStyle(
                      color: palette.green,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 5),
            if (!isFull)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(
                  color: palette.green,
                  borderRadius: BorderRadius.circular(2),
                ),
                child: Text(
                  'BETA',
                  style: TextStyle(
                    color: palette.accentForeground,
                    fontSize: 5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            const Spacer(),
            if (!isFull)
              IconButton(
                onPressed: () =>
                    Navigator.pushNamed(context, SettingsScreen.routeName),
                icon: const Icon(Icons.settings_outlined, size: 19),
                color: palette.text,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                tooltip: 'Configurações',
              )
            else
              Text(
                'FULL',
                style: TextStyle(
                  color: palette.green,
                  fontSize: 7,
                  fontWeight: FontWeight.w900,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);

    return SizedBox(
      height: 34,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: TextStyle(color: palette.text, fontSize: 8),
        cursorColor: palette.red,
        decoration: InputDecoration(
          prefixIcon: Icon(Icons.search, color: palette.mutedText, size: 14),
          hintText: 'Pesquisar faixas, artistas ou playlists...',
          hintStyle: TextStyle(color: palette.mutedText, fontSize: 7),
          filled: true,
          fillColor: palette.surface,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(color: palette.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(color: palette.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(color: palette.red),
          ),
        ),
      ),
    );
  }
}

class _LibraryTrack extends StatelessWidget {
  const _LibraryTrack({
    required this.title,
    required this.artist,
    required this.bpm,
    required this.color,
    required this.isPro,
    this.details,
    this.onTap,
    this.onEdit,
    this.onDelete,
    this.artworkBytes,
  });

  final String title;
  final String artist;
  final String bpm;
  final String? details;
  final Color color;
  final bool isPro;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final Uint8List? artworkBytes;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    final textScaler = MediaQuery.textScalerOf(context);

    final scaledHeight =
        50 + (textScaler.scale(8) - 8) * 1.6 + (textScaler.scale(6) - 6) * 2.4;

    final trackHeight =
        (scaledHeight > 50 ? scaledHeight : 50.0) + (details == null ? 0 : 8);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          constraints: BoxConstraints(minHeight: trackHeight),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              _Artwork(color: color, imageBytes: artworkBytes),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.text,
                        fontSize: 8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.secondaryText,
                        fontSize: 6,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      bpm,
                      style: TextStyle(
                        color: color,
                        fontSize: 6,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (details != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        details!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.secondaryText,
                          fontSize: 5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (onEdit != null)
                IconButton(
                  onPressed: onEdit,
                  icon: Icon(
                    Icons.edit_outlined,
                    color: palette.secondaryText,
                    size: 14,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 24,
                    height: 24,
                  ),
                  tooltip: 'Editar metadados',
                ),
              if (onDelete != null)
                IconButton(
                  onPressed: onDelete,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: palette.red,
                    size: 14,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 24,
                    height: 24,
                  ),
                  tooltip: 'Remover música',
                ),
              Icon(
                isPro
                    ? Icons.lock_outline_rounded
                    : Icons.library_music_outlined,
                color: isPro ? palette.red : palette.green,
                size: 14,
              ),
              if (isPro) ...[
                const SizedBox(width: 3),
                Text(
                  'PRO',
                  style: TextStyle(
                    color: palette.red,
                    fontSize: 5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryLoadError extends StatelessWidget {
  const _LibraryLoadError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Não foi possível carregar as músicas.',
            style: TextStyle(color: palette.red, fontSize: 8),
          ),
          const SizedBox(height: 3),
          Text(
            error.toString(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: palette.secondaryText, fontSize: 6),
          ),
          TextButton(onPressed: onRetry, child: const Text('Tentar novamente')),
        ],
      ),
    );
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork({required this.color, this.imageBytes});

  final Color color;
  final Uint8List? imageBytes;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);

    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withValues(alpha: 0.9), palette.control],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(4),
      ),
      child: imageBytes == null
          ? Icon(
              Icons.graphic_eq_rounded,
              color: Colors.white.withValues(alpha: 0.85),
              size: 20,
            )
          : ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.memory(
                imageBytes!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Icon(
                  Icons.graphic_eq_rounded,
                  color: Colors.white.withValues(alpha: 0.85),
                  size: 20,
                ),
              ),
            ),
    );
  }
}

class _SignupBanner extends StatelessWidget {
  const _SignupBanner({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);

    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 7),
        decoration: BoxDecoration(
          color: palette.surfaceAlt,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: palette.red),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.lock_outline_rounded, color: palette.red, size: 11),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'Libere Recomendações Ilimitadas',
                    style: TextStyle(
                      color: palette.text,
                      fontSize: 8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Crie uma conta para explorar playlists de demonstração\n'
              'e testar os controles locais do MixGo.',
              style: TextStyle(
                color: palette.secondaryText,
                fontSize: 6,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              height: 18,
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: palette.red,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                'CRIAR CONTA GRÁTIS',
                style: TextStyle(
                  color: palette.accentForeground,
                  fontSize: 6,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
