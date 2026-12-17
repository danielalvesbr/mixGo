import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart'
    show MidiDataReceivedEvent;

import '../models/song.dart';
import '../repositories/song_repository.dart';
import '../services/app_settings.dart';
import '../services/controller_session.dart';
import '../services/midi_service.dart';
import '../services/recommendation_service.dart';
import '../theme/mixgo_theme.dart';
import '../widgets/mixgo_bottom_nav.dart';
import '../widgets/master_volume_control.dart';

import 'ai_login_required_screen.dart';
import 'library_screen.dart';
import 'login_screen.dart';
import 'settings_screen.dart';

class ControllerBetaScreen extends StatefulWidget {
  const ControllerBetaScreen({required this.session, super.key});

  static const routeName = '/controller-beta';

  final ControllerSession session;

  @override
  State<ControllerBetaScreen> createState() => _ControllerBetaScreenState();
}

class _ControllerBetaScreenState extends State<ControllerBetaScreen>
    with RouteAware {
  final _midi = MidiService.instance;
  final _midiInputRouter = DeckMidiInputRouter();

  late final SongRepository _songRepository;
  late final ControllerSession _session;

  final RecommendationService _recommendationService = RecommendationService();
  StreamSubscription<MidiDataReceivedEvent>? _midiInputSubscription;

  bool _isLoadingSongs = false;
  String? _songsError;

  bool _didLoadSongs = false;
  bool _isRouteActive = false;
  ModalRoute<void>? _route;

  @override
  void initState() {
    super.initState();

    _session = widget.session;
    _songRepository = _session.songRepository;
    _session.addListener(_onSessionChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of<void>(context);
    if (route != null && !identical(route, _route)) {
      if (_route != null) controllerRouteObserver.unsubscribe(this);
      _route = route;
      controllerRouteObserver.subscribe(this, route);
    }

    if (_didLoadSongs) return;

    _didLoadSongs = true;

    final arguments = ModalRoute.of(context)?.settings.arguments;
    if (arguments is int &&
        _session.deckState(0).song == null &&
        _session.deckState(1).song == null) {
      setState(() => _isLoadingSongs = true);
      _loadSongs(arguments);
    }
  }

  @override
  void dispose() {
    controllerRouteObserver.unsubscribe(this);
    _deactivateMidi();
    _session.removeListener(_onSessionChanged);

    super.dispose();
  }

  @override
  void didPush() => _activateMidi();

  @override
  void didPopNext() => _activateMidi();

  @override
  void didPushNext() => _deactivateMidi();

  @override
  void didPop() => _deactivateMidi();

  void _activateMidi() {
    if (_isRouteActive) return;
    _isRouteActive = true;
    _midi.addListener(_onMidiChanged);
    _midiInputSubscription = _midi.incomingEvents?.listen(
      _onMidiInput,
      onError: (Object error) {
        debugPrint('[MIDI] Falha ao receber dados: ${error.runtimeType}');
      },
    );
    unawaited(_midi.refresh());
  }

  void _deactivateMidi() {
    if (!_isRouteActive) return;
    _isRouteActive = false;
    _midi.removeListener(_onMidiChanged);
    final subscription = _midiInputSubscription;
    _midiInputSubscription = null;
    if (subscription != null) unawaited(subscription.cancel());
  }

  void _onSessionChanged() {
    if (mounted) setState(() {});
  }

  void _onMidiChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  int _ch(int deck) => MidiMap.channelForDeck(deck);

  Future<void> _togglePlay(int deck) async {
    await _setDeckPlaying(
      deck,
      !_session.deckState(deck).isPlaying,
      sendMidi: true,
    );
  }

  void _setMasterVolume(double value) {
    unawaited(
      _session.setMasterVolume(value).catchError((Object error) {
        _showAudioError(error);
      }),
    );
  }

  void _pressCue(int deck) {
    _session.toggleBetaHotCue(deck);

    _midi.tap(_ch(deck), MidiMap.cue);
  }

  void _pressHotCue(int deck) {
    _session.toggleBetaHotCue(deck);

    _midi.tap(_ch(deck), MidiMap.padHotCue);
  }

  void _onJog(int deck, int ticks) {
    _moveJog(deck, ticks, sendMidi: true);
  }

  void _moveJog(int deck, int ticks, {required bool sendMidi}) {
    if (sendMidi) _midi.jog(_ch(deck), ticks);
    unawaited(
      _session.jog(deck, ticks).catchError((Object error) {
        _showAudioError(error);
      }),
    );
  }

  Future<void> _setDeckPlaying(
    int deck,
    bool shouldPlay, {
    bool sendMidi = false,
  }) async {
    if (_session.deckState(deck).isPlaying == shouldPlay) return;
    try {
      await _session.setDeckPlaying(deck, shouldPlay);
      if (sendMidi) _midi.tap(_ch(deck), MidiMap.play);
      final song = _session.deckState(deck).song;
      if (shouldPlay && song != null) {
        debugPrint(
          '[AUDIO] Tocando Deck ${deck == 0 ? 'A' : 'B'}: ${song.title}',
        );
      }
    } catch (error) {
      _showAudioError(error);
    }
  }

  void _showAudioError(Object error) {
    debugPrint('[AUDIO] Falha na controladora Beta: ${error.runtimeType}');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error is StateError &&
                  error.message ==
                      'Esta faixa não possui um arquivo de áudio associado.'
              ? 'Esta faixa não tem áudio associado. Importe o arquivo na biblioteca.'
              : 'Não foi possível reproduzir ou controlar esta faixa.',
        ),
      ),
    );
  }

  void _onMidiInput(MidiDataReceivedEvent event) {
    if (!_isRouteActive) return;
    _midiInputRouter.handle(
      event.message,
      onPlayToggle: (deck) =>
          unawaited(_setDeckPlaying(deck, !_session.deckState(deck).isPlaying)),
      onJog: (deck, ticks) => _moveJog(deck, ticks, sendMidi: false),
    );
  }

  Future<void> _loadSongs(int? selectedSongId) async {
    try {
      final songs = await _songRepository.getAllSongs();

      if (!mounted) return;

      if (songs.isEmpty) {
        setState(() {
          _songsError = 'Nenhuma música disponível.';
          _isLoadingSongs = false;
        });

        return;
      }

      final requestedSong = selectedSongId != null
          ? songs.firstWhere(
              (song) => song.id == selectedSongId,
              orElse: () => songs.first,
            )
          : songs.first;
      final currentSong = SongRepository.hasAudio(requestedSong)
          ? requestedSong
          : songs.firstWhere(
              SongRepository.hasAudio,
              orElse: () => requestedSong,
            );
      if (!SongRepository.hasAudio(currentSong)) {
        setState(() {
          _songsError = 'As faixas disponíveis não têm áudio. Importe um arquivo pela biblioteca.';
          _isLoadingSongs = false;
        });
        return;
      }

      await _session.loadSong(0, currentSong);

      final recommendations = _recommendationService.recommend(
        currentSong: currentSong,
        songs: songs.where(SongRepository.hasAudio).toList(),
        limit: 1,
      );
      if (recommendations.isNotEmpty) {
        await _session.loadSong(1, recommendations.first.song);
      }

      if (!mounted) return;

      _session.setBetaDeckBScore(
        recommendations.isEmpty ? null : recommendations.first.score,
      );
      setState(() {
        _songsError = null;
        _isLoadingSongs = false;
      });
    } catch (error) {
      if (!mounted) return;

      debugPrint(
        '[AUDIO] Falha ao inicializar a biblioteca Beta: ${error.runtimeType}',
      );
      setState(() {
        _songsError = 'Erro ao carregar músicas.';
        _isLoadingSongs = false;
      });
    }
  }

  Future<void> _loadSongForDeck(String deck) async {
    final song = await Navigator.push<Song>(
      context,
      MaterialPageRoute(
        builder: (context) =>
            LibraryScreen(deckAlvo: deck, repository: _songRepository),
      ),
    );

    if (!mounted || song == null) {
      return;
    }

    await _assignSongToDeck(song, deck);
  }

  Future<void> _openGeneralLibrary() async {
    final result = await Navigator.push<dynamic>(
      context,
      MaterialPageRoute(
        builder: (context) => LibraryScreen(repository: _songRepository),
      ),
    );

    if (!mounted || result is! Map) {
      return;
    }

    final song = result['song'];
    final target = result['deck'];

    if (song is! Song || target is! String) {
      return;
    }

    await _assignSongToDeck(song, target);
  }

  Future<void> _assignSongToDeck(Song song, String deck) async {
    final deckIndex = deck == 'Deck A' ? 0 : 1;
    try {
      await _session.loadSong(deckIndex, song);
    } catch (error) {
      _showAudioError(error);
      return;
    }

    if (deck == 'Deck B') _session.setBetaDeckBScore(null);
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsScope.of(context);
    final deckA = _session.deckState(0);
    final deckB = _session.deckState(1);
    final palette = MixGoPalette.of(context);

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Column(
          children: [
            _DeckHeader(
              onSettingsPressed: () =>
                  Navigator.pushNamed(context, SettingsScreen.routeName),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                child: Column(
                  children: [
                    if (_isLoadingSongs)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: CircularProgressIndicator(),
                      )
                    else if (_songsError != null)
                      Text(_songsError!, style: TextStyle(color: palette.red))
                    else
                      _TrackRow(
                        songDeckA: deckA.song,
                        songDeckB: deckB.song,
                        deckBScore: _session.betaDeckBScore,
                        positionA: deckA.position,
                        durationA: deckA.duration,
                        loadingA: deckA.isLoading,
                        positionB: deckB.position,
                        durationB: deckB.duration,
                        loadingB: deckB.isLoading,
                        onTapDeckA: () => _loadSongForDeck('Deck A'),
                        onTapDeckB: () => _loadSongForDeck('Deck B'),
                      ),
                    if (settings.showWaveform) ...[
                      const SizedBox(height: 8),
                      _Waveform(green: palette.green, cyan: palette.cyan),
                      const SizedBox(height: 10),
                    ] else
                      const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _DeckSide(
                            isLeft: true,
                            isCue: _session.betaHotCueForDeck(0),
                            onHotCue: () => _pressHotCue(0),
                            onJog: (ticks) => _onJog(0, ticks),
                          ),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          child: _DeckSide(
                            isLeft: false,
                            isCue: _session.betaHotCueForDeck(1),
                            onHotCue: () => _pressHotCue(1),
                            onJog: (ticks) => _onJog(1, ticks),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _TransportControls(
                            isLeft: true,
                            isCue: _session.betaHotCueForDeck(0),
                            onCue: () => _pressCue(0),
                            onPlay: () => _togglePlay(0),
                            isPlaying: deckA.isPlaying,
                          ),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          child: _TransportControls(
                            isLeft: false,
                            isCue: _session.betaHotCueForDeck(1),
                            onCue: () => _pressCue(1),
                            onPlay: () => _togglePlay(1),
                            isPlaying: deckB.isPlaying,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _SignupBanner(
                      onPressed: () =>
                          Navigator.pushNamed(context, LoginScreen.routeName),
                    ),
                    const SizedBox(height: 8),
                    MasterVolumeControl(
                      value: _session.masterVolume,
                      onChanged: _setMasterVolume,
                    ),
                  ],
                ),
              ),
            ),
            MixGoBottomNav(
              selected: MixGoNavItem.controller,
              onLibrary: _openGeneralLibrary,
              onAssistant: () =>
                  Navigator.pushNamed(context, AiLoginRequiredScreen.routeName),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeckHeader extends StatelessWidget {
  const _DeckHeader({required this.onSettingsPressed});

  final VoidCallback onSettingsPressed;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);

    final badgeTextColor = Theme.of(context).brightness == Brightness.dark
        ? Colors.black
        : Colors.white;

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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
              decoration: BoxDecoration(
                color: palette.green,
                borderRadius: BorderRadius.circular(2),
              ),
              child: Text(
                'BETA',
                style: TextStyle(
                  color: badgeTextColor,
                  fontSize: 5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const Spacer(),
            const _BetaMidiButton(),
            IconButton(
              onPressed: onSettingsPressed,
              icon: const Icon(Icons.settings_outlined, size: 19),
              color: palette.text,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
              tooltip: 'Configurações',
            ),
          ],
        ),
      ),
    );
  }
}

class _TrackRow extends StatelessWidget {
  const _TrackRow({
    required this.songDeckA,
    required this.songDeckB,
    required this.deckBScore,
    required this.positionA,
    required this.durationA,
    required this.loadingA,
    required this.positionB,
    required this.durationB,
    required this.loadingB,
    required this.onTapDeckA,
    required this.onTapDeckB,
  });

  final Song? songDeckA;
  final Song? songDeckB;
  final int? deckBScore;
  final Duration positionA;
  final Duration? durationA;
  final bool loadingA;
  final Duration positionB;
  final Duration? durationB;
  final bool loadingB;

  final VoidCallback onTapDeckA;
  final VoidCallback onTapDeckB;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Row(
      children: [
        Expanded(
          child: _TrackCard(
            cardKey: const ValueKey('track-deck-a'),
            deck: 'DECK A',
            title: songDeckA?.title ?? 'Toque p/ Carregar',
            artist: songDeckA?.artist ?? 'Vazio',
            bpm: songDeckA != null && songDeckA!.hasMetadata('bpm')
                ? '${songDeckA!.bpm} BPM'
                : '-- BPM',
            keyLabel: songDeckA?.key ?? '--',
            accent: palette.green,
            position: positionA,
            duration: durationA,
            isLoading: loadingA,
            onTap: onTapDeckA,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _TrackCard(
            cardKey: const ValueKey('track-deck-b'),
            deck: deckBScore != null
                ? 'DECK B • RECOMENDADA • $deckBScore%'
                : 'DECK B',
            title: songDeckB?.title ?? 'Toque p/ Carregar',
            artist: songDeckB?.artist ?? 'Vazio',
            bpm: songDeckB != null && songDeckB!.hasMetadata('bpm')
                ? '${songDeckB!.bpm} BPM'
                : '-- BPM',
            keyLabel: songDeckB?.key ?? '--',
            accent: palette.cyan,
            position: positionB,
            duration: durationB,
            isLoading: loadingB,
            onTap: onTapDeckB,
          ),
        ),
      ],
    );
  }
}

class _TrackCard extends StatelessWidget {
  const _TrackCard({
    required this.deck,
    required this.title,
    required this.artist,
    required this.bpm,
    required this.keyLabel,
    required this.accent,
    required this.position,
    required this.duration,
    required this.isLoading,
    required this.cardKey,
    this.onTap,
  });

  final String deck;
  final String title;
  final String artist;
  final String bpm;
  final String keyLabel;
  final Key cardKey;

  final Color accent;
  final Duration position;
  final Duration? duration;
  final bool isLoading;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    final progress = duration == null || duration!.inMilliseconds <= 0
        ? 0.0
        : (position.inMilliseconds / duration!.inMilliseconds)
              .clamp(0.0, 1.0)
              .toDouble();

    return InkWell(
      key: cardKey,
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.fromLTRB(8, 7, 8, 6),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: accent.withValues(alpha: 0.55)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    deck,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: accent,
                      fontSize: 6,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                Icon(Icons.folder_open_rounded, size: 8, color: accent),
              ],
            ),
            const SizedBox(height: 3),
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
            Row(
              children: [
                Text(
                  '$bpm · $keyLabel',
                  style: TextStyle(color: palette.secondaryText, fontSize: 6),
                ),
                const Spacer(),
                Flexible(
                  child: Text(
                    artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: palette.mutedText, fontSize: 6),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                Text(
                  formatPlaybackTime(position),
                  style: TextStyle(color: palette.secondaryText, fontSize: 5),
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: LinearProgressIndicator(
                    value: isLoading ? null : progress,
                    minHeight: 2,
                    backgroundColor: palette.surfaceAlt,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 3),
                Text(
                  formatPlaybackTime(duration),
                  style: TextStyle(color: palette.secondaryText, fontSize: 5),
                ),
                if (isLoading) ...[
                  const SizedBox(width: 3),
                  SizedBox(
                    width: 7,
                    height: 7,
                    child: CircularProgressIndicator(
                      strokeWidth: 1,
                      color: accent,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Waveform extends StatelessWidget {
  const _Waveform({required this.green, required this.cyan});

  final Color green;
  final Color cyan;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: CustomPaint(
        painter: _WaveformPainter(green: green, cyan: cyan),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({required this.green, required this.cyan});

  final Color green;
  final Color cyan;

  @override
  void paint(Canvas canvas, Size size) {
    final greenPaint = Paint()
      ..color = green
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;

    final cyanPaint = Paint()
      ..color = cyan
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;

    final center = size.height / 2;

    final count = math.max(1, (size.width / 4).floor());

    for (var index = 0; index < count; index++) {
      final x = index * size.width / count + 2;

      final wave =
          (math.sin(index * 1.9) * 0.35 + math.sin(index * 0.43) * 0.35 + 0.3) *
          size.height;

      final height = wave.abs().clamp(3.0, size.height * 0.85).toDouble();

      canvas.drawLine(
        Offset(x, center - height / 2),
        Offset(x, center + height / 2),
        index < count * 0.48 ? greenPaint : cyanPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) {
    return oldDelegate.green != green || oldDelegate.cyan != cyan;
  }
}

class _BetaMidiButton extends StatelessWidget {
  const _BetaMidiButton();

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);

    final midi = MidiService.instance;

    return ListenableBuilder(
      listenable: midi,
      builder: (context, _) {
        final last = midi.lastLog;

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (last != null)
              Container(
                constraints: const BoxConstraints(maxWidth: 180),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: midi.isConnected ? palette.green : palette.cyan,
                  ),
                ),
                child: Text(
                  '[${last.hexBytes}]${last.summary}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.text,
                    fontSize: 5.5,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            IconButton(
              onPressed: () => Navigator.pushNamed(context, '/controller-full'),
              icon: Icon(
                Icons.piano_rounded,
                color: midi.isConnected ? palette.green : palette.mutedText,
                size: 19,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
              tooltip: 'Abrir Controlador Full & Monitor MIDI',
            ),
          ],
        );
      },
    );
  }
}

class _DeckSide extends StatelessWidget {
  const _DeckSide({
    required this.isLeft,
    required this.isCue,
    required this.onHotCue,
    required this.onJog,
  });

  final bool isLeft;
  final bool isCue;

  final VoidCallback onHotCue;
  final ValueChanged<int> onJog;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);

    final color = isLeft ? palette.green : palette.cyan;

    return Column(
      children: [
        _JogWheel(accent: color, onTicks: onJog),
        const SizedBox(height: 7),
        GestureDetector(
          onTap: onHotCue,
          child: Container(
            width: 22,
            height: 15,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isCue ? palette.green : palette.surfaceAlt,
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              'HOT CUE',
              style: TextStyle(
                color: isCue ? palette.accentForeground : palette.mutedText,
                fontSize: 3,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _JogWheel extends StatefulWidget {
  const _JogWheel({required this.accent, required this.onTicks});

  final Color accent;
  final ValueChanged<int> onTicks;

  @override
  State<_JogWheel> createState() => _JogWheelState();
}

class _JogWheelState extends State<_JogWheel> {
  static const _ticksPerTurn = 128;

  double _turns = 0;
  double? _previousAngle;
  double _tickRemainder = 0;

  double _angleForPosition(Offset position) {
    const center = Offset(45, 45);

    return math.atan2(position.dy - center.dy, position.dx - center.dx);
  }

  void _startCircularGesture(DragStartDetails details) {
    _previousAngle = _angleForPosition(details.localPosition);
  }

  void _updateCircularGesture(DragUpdateDetails details) {
    final currentAngle = _angleForPosition(details.localPosition);

    final previousAngle = _previousAngle;

    if (previousAngle == null) {
      _previousAngle = currentAngle;
      return;
    }

    var delta = currentAngle - previousAngle;

    if (delta > math.pi) {
      delta -= math.pi * 2;
    }

    if (delta < -math.pi) {
      delta += math.pi * 2;
    }

    final turnsDelta = delta / (math.pi * 2);

    setState(() {
      _turns += turnsDelta;
    });

    _previousAngle = currentAngle;

    _tickRemainder += turnsDelta * _ticksPerTurn;

    final ticks = _tickRemainder.truncate();

    if (ticks != 0) {
      _tickRemainder -= ticks;

      widget.onTicks(ticks);
    }
  }

  void _endCircularGesture([DragEndDetails? details]) {
    _previousAngle = null;
    _tickRemainder = 0;
  }

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);

    return GestureDetector(
      onPanStart: _startCircularGesture,
      onPanUpdate: _updateCircularGesture,
      onPanEnd: _endCircularGesture,
      onPanCancel: _endCircularGesture,
      child: SizedBox(
        width: 90,
        height: 90,
        child: CustomPaint(
          painter: _JogWheelPainter(
            accent: widget.accent,
            turns: _turns,
            outerColor: palette.control,
            innerColor: palette.background,
          ),
        ),
      ),
    );
  }
}

class _JogWheelPainter extends CustomPainter {
  const _JogWheelPainter({
    required this.accent,
    required this.turns,
    required this.outerColor,
    required this.innerColor,
  });

  final Color accent;
  final double turns;
  final Color outerColor;
  final Color innerColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);

    final radius = size.width * 0.39;

    final outer = Paint()
      ..color = outerColor
      ..style = PaintingStyle.fill;

    final ring = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final inner = Paint()
      ..color = innerColor
      ..style = PaintingStyle.fill;

    final marker = Paint()
      ..color = accent
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius + 8, outer);

    canvas.drawCircle(center, radius + 8, ring);

    canvas.drawCircle(center, radius - 1, inner);

    final angle = turns * math.pi * 2 - math.pi / 2;

    canvas.drawLine(
      center +
          Offset(
            math.cos(angle) * (radius - 4),
            math.sin(angle) * (radius - 4),
          ),
      center +
          Offset(
            math.cos(angle) * (radius + 4),
            math.sin(angle) * (radius + 4),
          ),
      marker,
    );
  }

  @override
  bool shouldRepaint(covariant _JogWheelPainter oldDelegate) {
    return oldDelegate.turns != turns ||
        oldDelegate.accent != accent ||
        oldDelegate.outerColor != outerColor ||
        oldDelegate.innerColor != innerColor;
  }
}

class _TransportControls extends StatelessWidget {
  const _TransportControls({
    required this.isLeft,
    required this.isCue,
    required this.onCue,
    required this.onPlay,
    required this.isPlaying,
  });

  final bool isLeft;
  final bool isCue;
  final bool isPlaying;

  final VoidCallback onCue;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);

    final accent = isLeft ? palette.green : palette.cyan;

    return Row(
      mainAxisAlignment: isLeft
          ? MainAxisAlignment.start
          : MainAxisAlignment.end,
      children: [
        _RoundControl(
          label: 'CUE',
          color: isCue ? accent : palette.mutedText,
          onPressed: onCue,
        ),
        const SizedBox(width: 6),
        _RoundControl(
          icon: isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
          color: accent,
          onPressed: onPlay,
        ),
      ],
    );
  }
}

class _RoundControl extends StatelessWidget {
  const _RoundControl({
    this.label,
    this.icon,
    required this.color,
    required this.onPressed,
  });

  final String? label;
  final IconData? icon;

  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);

    return Material(
      color: palette.control,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 26,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: color.withValues(alpha: 0.8)),
          ),
          child: icon == null
              ? Text(
                  label!,
                  style: TextStyle(
                    color: color,
                    fontSize: 6,
                    fontWeight: FontWeight.w900,
                  ),
                )
              : Icon(icon, color: color, size: 14),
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
          color: palette.surface,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: palette.purple),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.workspace_premium_outlined,
                  color: palette.purple,
                  size: 12,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'Libere Recomendações ilimitadas',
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
                color: palette.purple,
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
