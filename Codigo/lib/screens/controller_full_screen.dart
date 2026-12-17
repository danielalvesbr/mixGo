import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart'
    show MidiDataReceivedEvent;

import '../models/song.dart';
import '../repositories/song_repository.dart';
import '../services/app_settings.dart';
import '../services/controller_session.dart';
import '../services/deck_audio_engine.dart';
import '../services/midi_service.dart';
import '../theme/mixgo_theme.dart';
import '../widgets/mixgo_bottom_nav.dart';
import '../widgets/master_volume_control.dart';
import 'assistant_screen.dart';
import 'library_full_screen.dart';
import 'settings_full_screen.dart';

class ControllerFullScreen extends StatefulWidget {
  const ControllerFullScreen({required this.session, super.key});

  static const routeName = '/controller-full';
  final ControllerSession session;

  @override
  State<ControllerFullScreen> createState() => _ControllerFullScreenState();
}

class _ControllerFullScreenState extends State<ControllerFullScreen>
    with RouteAware {
  final _midi = MidiService.instance;
  final _midiInputRouter = DeckMidiInputRouter();
  late final SongRepository _songRepository;
  late final ControllerSession _session;
  StreamSubscription<MidiDataReceivedEvent>? _midiInputSubscription;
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
    if (mounted) setState(() {});
  }

  int _ch(int deck) => MidiMap.channelForDeck(deck);

  Future<void> _togglePlay(int deck) => _setDeckPlaying(
    deck,
    !_session.deckState(deck).isPlaying,
    sendMidi: true,
  );

  void _setMasterVolume(double value) {
    unawaited(
      _session.setMasterVolume(value).catchError((Object error) {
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

  void _pressCue(int deck) => _midi.tap(_ch(deck), MidiMap.cue);

  void _toggleHeadphoneCue(int deck) {
    _session.toggleFullHeadphoneCue(deck);
    _midi.tap(_ch(deck), MidiMap.headphoneCue);
  }

  void _selectMode(int deck, int mode) {
    _session.setFullActiveMode(deck, mode);
    _midi.tap(_ch(deck), MidiMap.padHotCue + mode);
  }

  void _pressPerformancePad(int deck, int padIndex) {
    final mode = _session.fullActiveModeForDeck(deck);
    _session.setFullActivePad(deck, padIndex);
    _midi.tap(_ch(deck), MidiMap.performancePadNote(mode, padIndex));
  }

  void _setFader(int deck, double value) {
    _session.setFullFader(deck, value);
    _midi.controlChangeNormalized(_ch(deck), MidiMap.volume, value);
  }

  void _setKnob(int deck, int knob, double value) {
    _session.setFullKnob(deck, knob, value);
    _midi.controlChangeNormalized(_ch(deck), MidiMap.gain + knob, value);
  }

  void _setCrossfader(double value) {
    _session.setFullCrossfader(value);
    _midi.controlChangeNormalized(
      MidiMap.mixerChannel,
      MidiMap.crossfader,
      value,
    );
  }

  void _onJog(int deck, int ticks, {bool sendMidi = true}) {
    if (sendMidi) _midi.jog(_ch(deck), ticks);
    unawaited(
      _session.jog(deck, ticks).catchError((Object error) {
        _showAudioError(error);
      }),
    );
  }

  void _onMidiInput(MidiDataReceivedEvent event) {
    if (!_isRouteActive) return;
    _midiInputRouter.handle(
      event.message,
      onPlayToggle: (deck) =>
          unawaited(_setDeckPlaying(deck, !_session.deckState(deck).isPlaying)),
      onJog: (deck, ticks) => _onJog(deck, ticks, sendMidi: false),
    );
  }

  void _showAudioError(Object error) {
    debugPrint('[AUDIO] Falha na controladora Full: ${error.runtimeType}');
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

  Future<void> _loadSongForDeck(int deck) async {
    final song = await Navigator.push<Song>(
      context,
      MaterialPageRoute(
        builder: (context) => LibraryFullScreen(
          deckAlvo: deck == 0 ? 'Deck A' : 'Deck B',
          repository: _songRepository,
        ),
      ),
    );
    if (!mounted || song == null) return;
    try {
      await _session.loadSong(deck, song);
    } catch (error) {
      _showAudioError(error);
    }
  }

  Future<void> _openGeneralLibrary() async {
    final result = await Navigator.push<dynamic>(
      context,
      MaterialPageRoute(
        builder: (context) => LibraryFullScreen(repository: _songRepository),
      ),
    );
    if (!mounted || result is! Map) return;
    final song = result['song'];
    final target = result['deck'];
    if (song is! Song || target is! String) return;
    final deck = target == 'Deck A'
        ? 0
        : target == 'Deck B'
        ? 1
        : -1;
    if (deck == -1) return;
    try {
      await _session.loadSong(deck, song);
    } catch (error) {
      _showAudioError(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsScope.of(context);
    final palette = MixGoPalette.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final recommendationHeight = 49 + (textScaler.scale(8) - 8) * 3;
    final deckA = _session.deckState(0);
    final deckB = _session.deckState(1);
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Column(
          children: [
            const _FullHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
                child: Column(
                  children: [
                    _FullTrackRow(
                      deckA: deckA,
                      deckB: deckB,
                      onTapDeckA: () => _loadSongForDeck(0),
                      onTapDeckB: () => _loadSongForDeck(1),
                    ),
                    if (settings.showWaveform) ...[
                      const SizedBox(height: 7),
                      _FullWaveform(green: palette.green, cyan: palette.cyan),
                      const SizedBox(height: 8),
                    ] else
                      const SizedBox(height: 7),
                    Row(
                      children: [
                        for (var deck = 0; deck < 2; deck++) ...[
                          if (deck == 1) const SizedBox(width: 15),
                          Expanded(
                            child: _FullDeck(
                              isLeft: deck == 0,
                              song: _session.deckState(deck).song,
                              isHeadphoneCue: _session.fullHeadphoneCueForDeck(
                                deck,
                              ),
                              activeMode: _session.fullActiveModeForDeck(deck),
                              activePad: _session.fullActivePadForDeck(deck),
                              knobs: _session.fullKnobsForDeck(deck),
                              faderValue: _session.fullFaderForDeck(deck),
                              onHeadphoneCue: () => _toggleHeadphoneCue(deck),
                              onSelectMode: (mode) => _selectMode(deck, mode),
                              onPerformancePad: (pad) =>
                                  _pressPerformancePad(deck, pad),
                              onKnob: (knob, value) =>
                                  _setKnob(deck, knob, value),
                              onFader: (value) => _setFader(deck, value),
                              onJog: (ticks) => _onJog(deck, ticks),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    _FullMixerRow(
                      value: _session.fullCrossfader,
                      onChanged: _setCrossfader,
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        _FullTransport(
                          isLeft: true,
                          isPlaying: deckA.isPlaying,
                          onCue: () => _pressCue(0),
                          onPlay: () => _togglePlay(0),
                        ),
                        const Spacer(),
                        _FullTransport(
                          isLeft: false,
                          isPlaying: deckB.isPlaying,
                          onCue: () => _pressCue(1),
                          onPlay: () => _togglePlay(1),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _RecommendationCard(height: recommendationHeight),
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
              onAssistant: () => Navigator.pushReplacementNamed(
                context,
                AssistantScreen.routeName,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FullHeader extends StatelessWidget {
  const _FullHeader();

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
                'FULL',
                style: TextStyle(
                  color: badgeTextColor,
                  fontSize: 5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const Spacer(),
            const _MidiButton(),
            IconButton(
              onPressed: () =>
                  Navigator.pushNamed(context, SettingsFullScreen.routeName),
              icon: Icon(
                Icons.settings_outlined,
                color: palette.text,
                size: 19,
              ),
              tooltip: 'Configurações',
            ),
          ],
        ),
      ),
    );
  }
}

class _MidiButton extends StatelessWidget {
  const _MidiButton();

  Future<void> _openPicker(BuildContext context) async {
    final midi = MidiService.instance;
    if (!context.mounted) return;
    unawaited(midi.refresh(autoConnect: false));
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => ListenableBuilder(
        listenable: midi,
        builder: (context, _) => AlertDialog(
          title: const Text('Dispositivo & Monitor MIDI'),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Dispositivos detectados:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  if (midi.devices.isEmpty)
                    Text(
                      midi.lastError ??
                          'Nenhum dispositivo MIDI externo conectado.\n'
                              'O monitor abaixo exibe em tempo real todos os '
                              'sinais MIDI gerados pelos controles da tela.',
                      style: const TextStyle(fontSize: 12),
                    )
                  else
                    for (final device in midi.devices)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(device.name),
                        trailing: midi.connectedDevice?.id == device.id
                            ? const Icon(Icons.check_circle, size: 18)
                            : null,
                        onTap: () => midi.connect(device),
                      ),
                  const Divider(height: 16),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Últimos sinais MIDI enviados:',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (midi.recentLogs.isNotEmpty)
                        TextButton(
                          onPressed: midi.clearLogs,
                          child: const Text('Limpar'),
                        ),
                    ],
                  ),
                  if (midi.recentLogs.isEmpty)
                    const Text(
                      'Mova um jog, fader, knob ou aperte um botão para ver o código MIDI.',
                      style: TextStyle(fontSize: 11),
                    )
                  else
                    for (final entry in midi.recentLogs.take(8))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          '[${entry.hexBytes}] ${entry.summary}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
          actions: [
            if (midi.isConnected)
              TextButton(
                onPressed: midi.disconnect,
                child: const Text('Desconectar'),
              ),
            TextButton(
              onPressed: () => midi.refresh(autoConnect: false),
              child: const Text('Atualizar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Fechar'),
            ),
          ],
        ),
      ),
    );
  }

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
              GestureDetector(
                onTap: () => _openPicker(context),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 190),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: midi.isConnected ? palette.green : palette.cyan,
                    ),
                  ),
                  child: Text(
                    '[${last.hexBytes}] ${last.summary}',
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
              ),
            IconButton(
              onPressed: () => _openPicker(context),
              icon: Icon(
                Icons.piano_rounded,
                color: midi.isConnected ? palette.green : palette.mutedText,
                size: 19,
              ),
              tooltip: midi.isConnected
                  ? 'MIDI: ${midi.connectedDevice!.name}'
                  : 'Monitor & Dispositivos MIDI',
            ),
          ],
        );
      },
    );
  }
}

class _FullTrackRow extends StatelessWidget {
  const _FullTrackRow({
    required this.deckA,
    required this.deckB,
    required this.onTapDeckA,
    required this.onTapDeckB,
  });

  final DeckAudioState deckA;
  final DeckAudioState deckB;
  final VoidCallback onTapDeckA;
  final VoidCallback onTapDeckB;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Row(
      children: [
        Expanded(
          child: _FullTrackCard(
            deck: 'DECK A  •  CARREGAR',
            song: deckA.song,
            accent: palette.green,
            position: deckA.position,
            duration: deckA.duration,
            isLoading: deckA.isLoading,
            onTap: onTapDeckA,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _FullTrackCard(
            deck: 'DECK B  •  CARREGAR',
            song: deckB.song,
            accent: palette.cyan,
            position: deckB.position,
            duration: deckB.duration,
            isLoading: deckB.isLoading,
            onTap: onTapDeckB,
          ),
        ),
      ],
    );
  }
}

class _FullTrackCard extends StatelessWidget {
  const _FullTrackCard({
    required this.deck,
    required this.song,
    required this.accent,
    required this.position,
    required this.duration,
    required this.isLoading,
    required this.onTap,
  });

  final String deck;
  final Song? song;
  final Color accent;
  final Duration position;
  final Duration? duration;
  final bool isLoading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    final progress = duration == null || duration!.inMilliseconds <= 0
        ? 0.0
        : (position.inMilliseconds / duration!.inMilliseconds)
              .clamp(0.0, 1.0)
              .toDouble();
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.fromLTRB(8, 7, 7, 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: accent.withValues(alpha: 0.55)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                deck,
                style: TextStyle(
                  color: accent,
                  fontSize: 6,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                song?.title ?? 'Toque p/ carregar',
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
                    song?.hasMetadata('bpm') != true
                        ? '-- BPM'
                        : '${song!.bpm} BPM',
                    style: TextStyle(
                      color: accent,
                      fontSize: 6,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Flexible(
                    child: Text(
                      song == null
                          ? 'Biblioteca'
                          : (song!.artist.isEmpty
                                ? 'Artista não informado'
                                : song!.artist),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: palette.mutedText, fontSize: 5),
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
      ),
    );
  }
}

class _FullWaveform extends StatelessWidget {
  const _FullWaveform({required this.green, required this.cyan});

  final Color green;
  final Color cyan;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 34,
    child: CustomPaint(
      painter: _FullWaveformPainter(green: green, cyan: cyan),
      child: const SizedBox.expand(),
    ),
  );
}

class _FullWaveformPainter extends CustomPainter {
  const _FullWaveformPainter({required this.green, required this.cyan});

  final Color green;
  final Color cyan;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.height / 2;
    final greenPaint = Paint()
      ..color = green
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final cyanPaint = Paint()
      ..color = cyan
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final count = math.max(1, (size.width / 4).floor());
    for (var index = 0; index < count; index++) {
      final x = index * size.width / count + 2;
      final height =
          ((math.sin(index * 1.9) * 0.35 +
                      math.sin(index * 0.43) * 0.35 +
                      0.3) *
                  size.height)
              .abs()
              .clamp(3.0, size.height * 0.85);
      canvas.drawLine(
        Offset(x, center - height / 2),
        Offset(x, center + height / 2),
        index < count * 0.48 ? greenPaint : cyanPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FullWaveformPainter oldDelegate) =>
      oldDelegate.green != green || oldDelegate.cyan != cyan;
}

class _FullDeck extends StatelessWidget {
  const _FullDeck({
    required this.isLeft,
    required this.song,
    required this.isHeadphoneCue,
    required this.activeMode,
    required this.activePad,
    required this.knobs,
    required this.faderValue,
    required this.onHeadphoneCue,
    required this.onSelectMode,
    required this.onPerformancePad,
    required this.onKnob,
    required this.onFader,
    required this.onJog,
  });

  final bool isLeft;
  final Song? song;
  final bool isHeadphoneCue;
  final int activeMode;
  final int? activePad;
  final List<double> knobs;
  final double faderValue;
  final VoidCallback onHeadphoneCue;
  final ValueChanged<int> onSelectMode;
  final ValueChanged<int> onPerformancePad;
  final void Function(int knob, double value) onKnob;
  final ValueChanged<double> onFader;
  final ValueChanged<int> onJog;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    final accent = isLeft ? palette.green : palette.cyan;
    const knobLabels = ['HIGH', 'MID', 'LOW'];
    return Column(
      children: [
        _FullJogWheel(accent: accent, onTicks: onJog),
        const SizedBox(height: 5),
        _PadModeRow(activeMode: activeMode, onSelectMode: onSelectMode),
        const SizedBox(height: 5),
        _PerformancePadRow(
          activeMode: activeMode,
          activePad: activePad,
          onPad: onPerformancePad,
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (var index = 0; index < knobLabels.length; index++)
              _Knob(
                label: knobLabels[index],
                value: knobs[index],
                onChanged: (value) => onKnob(index, value),
              ),
          ],
        ),
        const SizedBox(height: 4),
        _ChannelFader(value: faderValue, accent: accent, onChanged: onFader),
        const SizedBox(height: 3),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              isLeft ? 'CH A' : 'CH B',
              style: TextStyle(
                color: accent,
                fontSize: 5,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              song?.hasMetadata('bpm') == true ? '${song!.bpm} BPM' : '-- BPM',
              style: TextStyle(color: palette.mutedText, fontSize: 5),
            ),
          ],
        ),
        const SizedBox(height: 4),
        _SmallCueButton(
          label: 'PFL',
          active: isHeadphoneCue,
          accent: accent,
          onPressed: onHeadphoneCue,
        ),
      ],
    );
  }
}

class _FullJogWheel extends StatefulWidget {
  const _FullJogWheel({required this.accent, required this.onTicks});

  final Color accent;
  final double diameter = 104;

  /// Chamado com o número de "ticks" MIDI (positivo = horário).
  final ValueChanged<int> onTicks;

  @override
  State<_FullJogWheel> createState() => _FullJogWheelState();
}

class _FullJogWheelState extends State<_FullJogWheel> {
  /// Ticks MIDI por volta completa do jog.
  static const _ticksPerTurn = 128;

  double _turns = 0;
  double? _previousAngle;
  double _tickRemainder = 0;

  double _angleForPosition(Offset position) {
    final half = widget.diameter / 2;
    return math.atan2(position.dy - half, position.dx - half);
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
    if (delta > math.pi) delta -= math.pi * 2;
    if (delta < -math.pi) delta += math.pi * 2;

    final turnsDelta = delta / (math.pi * 2);
    setState(() => _turns += turnsDelta);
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
        width: widget.diameter,
        height: widget.diameter,
        child: CustomPaint(
          painter: _FullJogPainter(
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

class _FullJogPainter extends CustomPainter {
  const _FullJogPainter({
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
    final radius = size.width * 0.37;
    final outer = Paint()..color = outerColor;
    final ring = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final inner = Paint()..color = innerColor;
    final marker = Paint()
      ..color = accent
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius + 7, outer);
    canvas.drawCircle(center, radius + 7, ring);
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
  bool shouldRepaint(covariant _FullJogPainter oldDelegate) =>
      oldDelegate.turns != turns ||
      oldDelegate.accent != accent ||
      oldDelegate.outerColor != outerColor ||
      oldDelegate.innerColor != innerColor;
}

class _PadModeRow extends StatelessWidget {
  const _PadModeRow({required this.activeMode, required this.onSelectMode});

  final int activeMode;
  final ValueChanged<int> onSelectMode;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    const labels = ['HOT CUE', 'LOOP', 'BEAT', 'SAMPLE'];
    return Row(
      children: [
        for (var index = 0; index < labels.length; index++) ...[
          if (index > 0) const SizedBox(width: 4),
          Expanded(
            child: GestureDetector(
              onTap: () => onSelectMode(index),
              child: Container(
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: activeMode == index ? palette.green : palette.control,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: activeMode == index
                        ? palette.green
                        : palette.green.withValues(alpha: 0.55),
                  ),
                ),
                child: Text(
                  labels[index],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: activeMode == index
                        ? palette.accentForeground
                        : palette.secondaryText,
                    fontSize: 4.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _PerformancePadRow extends StatelessWidget {
  const _PerformancePadRow({
    required this.activeMode,
    required this.activePad,
    required this.onPad,
  });

  final int activeMode;
  final int? activePad;
  final ValueChanged<int> onPad;

  static const List<List<String>> _labelsByMode = [
    ['CUE 1', 'CUE 2', 'CUE 3', 'CUE 4'],
    ['1/4', '1/2', '1', '2'],
    ['BEAT 1', 'BEAT 2', 'BEAT 3', 'BEAT 4'],
    ['SAMP 1', 'SAMP 2', 'SAMP 3', 'SAMP 4'],
  ];

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    final labels = _labelsByMode[activeMode.clamp(0, 3)];
    return Row(
      children: [
        for (var index = 0; index < 4; index++) ...[
          if (index > 0) const SizedBox(width: 4),
          Expanded(
            child: GestureDetector(
              onTap: () => onPad(index),
              child: Container(
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: activePad == index ? palette.green : palette.control,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: activePad == index
                        ? palette.green
                        : palette.green.withValues(alpha: 0.65),
                    width: activePad == index ? 1.5 : 1.0,
                  ),
                ),
                child: Text(
                  labels[index],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: activePad == index
                        ? palette.accentForeground
                        : palette.text,
                    fontSize: 5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Knob extends StatelessWidget {
  const _Knob({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;

  /// 0.0 a 1.0 (0.5 = centro).
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    // Gira de -135° a +135°.
    final angle = (value - 0.5) * (math.pi * 1.5);
    return Column(
      children: [
        GestureDetector(
          onDoubleTap: () => onChanged(0.5),
          onVerticalDragUpdate: (details) =>
              onChanged((value - details.delta.dy / 60).clamp(0.0, 1.0)),
          onHorizontalDragUpdate: (details) =>
              onChanged((value + details.delta.dx / 60).clamp(0.0, 1.0)),
          child: Transform.rotate(
            angle: angle,
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: palette.control,
                border: Border.all(color: palette.border, width: 1.5),
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: 2.5,
                  height: 8,
                  child: ColoredBox(color: palette.text),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            color: palette.mutedText,
            fontSize: 5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _ChannelFader extends StatelessWidget {
  const _ChannelFader({
    required this.value,
    required this.accent,
    required this.onChanged,
  });

  final double value;
  final Color accent;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return GestureDetector(
      onVerticalDragUpdate: (details) =>
          onChanged((value - details.delta.dy / 80).clamp(0.0, 1.0)),
      child: SizedBox(
        height: 42,
        child: CustomPaint(
          painter: _FaderPainter(
            value: value,
            accent: accent,
            trackColor: palette.border,
            handleColor: palette.text,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _FaderPainter extends CustomPainter {
  const _FaderPainter({
    required this.value,
    required this.accent,
    required this.trackColor,
    required this.handleColor,
  });

  final double value;
  final Color accent;
  final Color trackColor;
  final Color handleColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.width / 2;
    final track = Paint()
      ..color = trackColor
      ..strokeWidth = 2;
    final fill = Paint()
      ..color = accent
      ..strokeWidth = 2;
    final top = 4.0;
    final bottom = size.height - 4;
    final y = bottom - (bottom - top) * value;
    canvas.drawLine(Offset(center, top), Offset(center, bottom), track);
    canvas.drawLine(Offset(center, y), Offset(center, bottom), fill);
    canvas.drawRect(
      Rect.fromCenter(center: Offset(center, y), width: 12, height: 5),
      Paint()..color = handleColor,
    );
  }

  @override
  bool shouldRepaint(covariant _FaderPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.accent != accent ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.handleColor != handleColor;
}

class _FullMixerRow extends StatelessWidget {
  const _FullMixerRow({required this.value, required this.onChanged});

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return GestureDetector(
      onHorizontalDragUpdate: (details) =>
          onChanged((value + details.delta.dx / 150).clamp(0.0, 1.0)),
      child: SizedBox(
        height: 24,
        child: CustomPaint(
          painter: _CrossfaderPainter(
            value: value,
            trackColor: palette.border,
            handleColor: palette.text,
            labelColor: palette.mutedText,
            textScaler: MediaQuery.textScalerOf(context),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _CrossfaderPainter extends CustomPainter {
  const _CrossfaderPainter({
    required this.value,
    required this.trackColor,
    required this.handleColor,
    required this.labelColor,
    required this.textScaler,
  });

  final double value;
  final Color trackColor;
  final Color handleColor;
  final Color labelColor;
  final TextScaler textScaler;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final left = size.width * 0.14;
    final right = size.width * 0.86;
    canvas.drawLine(
      Offset(left, y),
      Offset(right, y),
      Paint()
        ..color = trackColor
        ..strokeWidth = 2,
    );
    final x = left + (right - left) * value;
    canvas.drawRect(
      Rect.fromCenter(center: Offset(x, y), width: 14, height: 6),
      Paint()..color = handleColor,
    );
    final labelStyle = TextStyle(color: labelColor, fontSize: 4);
    final leftText = TextSpan(text: 'A', style: labelStyle);
    final rightText = TextSpan(text: 'B', style: labelStyle);
    TextPainter(
        text: leftText,
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      )
      ..layout()
      ..paint(canvas, Offset(left - 2, y + 7));
    TextPainter(
        text: rightText,
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      )
      ..layout()
      ..paint(canvas, Offset(right - 2, y + 7));
  }

  @override
  bool shouldRepaint(covariant _CrossfaderPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.handleColor != handleColor ||
      oldDelegate.labelColor != labelColor ||
      oldDelegate.textScaler != textScaler;
}

class _SmallCueButton extends StatelessWidget {
  const _SmallCueButton({
    required this.label,
    required this.active,
    required this.accent,
    required this.onPressed,
  });

  final String label;
  final bool active;
  final Color accent;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        width: 27,
        height: 19,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? accent : palette.control,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: accent),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? palette.accentForeground : accent,
            fontSize: 6,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }
}

class _FullTransport extends StatelessWidget {
  const _FullTransport({
    required this.isLeft,
    required this.isPlaying,
    required this.onCue,
    required this.onPlay,
  });

  final bool isLeft;
  final bool isPlaying;
  final VoidCallback onCue;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    final accent = isLeft ? palette.green : palette.cyan;
    return Row(
      children: [
        _SmallCueButton(
          label: 'CUE',
          active: false,
          accent: accent,
          onPressed: onCue,
        ),
        const SizedBox(width: 5),
        GestureDetector(
          onTap: onPlay,
          child: Container(
            width: 26,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: palette.control,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: accent),
            ),
            child: Icon(
              isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: accent,
              size: 15,
            ),
          ),
        ),
      ],
    );
  }
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Container(
      width: double.infinity,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: palette.surfaceAlt,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: palette.purple),
      ),
      child: Row(
        children: [
          Icon(Icons.auto_awesome_rounded, color: palette.purple, size: 13),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'MOCK RECOMMENDATION',
                  style: TextStyle(
                    color: palette.purple,
                    fontSize: 5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Bossa Groove — 124 BPM',
                  style: TextStyle(
                    color: palette.text,
                    fontSize: 8,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  'Preview local da interface',
                  style: TextStyle(color: palette.secondaryText, fontSize: 5),
                ),
              ],
            ),
          ),
          Container(
            height: 21,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: palette.purple,
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Text(
              'CARREGAR',
              style: TextStyle(
                color: Colors.white,
                fontSize: 5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
