import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';
import 'package:flutter_midi_command/flutter_midi_command_messages.dart';

/// Mapa MIDI do MixGo (para mapear no VirtualDJ via "MIDI Learn").
///
/// Canal MIDI (1-16 → índice 0-15):
///  - Deck A: canal 1 | Deck B: canal 2 | Mixer global: canal 3.
///
/// Notas (Note On vel. 127 = pressionado, Note Off = solto):
///  - [play], [cue], [headphoneCue], [pad0..pad3]
/// Controles contínuos (CC 0-127):
///  - [jog] (relativo: 64 = parado, >64 horário, <64 anti-horário)
///  - [gain], [mid], [low], [volume] (por deck) e [crossfader] (canal 3).
class MidiMap {
  const MidiMap._();

  static const int deckAChannel = 0;
  static const int deckBChannel = 1;
  static const int mixerChannel = 2;

  // Notas
  static const int play = 0x00;
  static const int cue = 0x01;
  static const int headphoneCue = 0x02;
  // Seletor de modo dos pads (0 = HOT CUE, 1 = LOOP, 2 = BEAT, 3 = SAMPLE)
  static const int padHotCue = 0x10;
  static const int padLoop = 0x11;
  static const int padBeat = 0x12;
  static const int padSample = 0x13;
  // 4 Performance Pads por modo:
  //  - HOT CUE 1..4 : 0x20..0x23
  //  - LOOP 1..4    : 0x30..0x33
  //  - BEAT 1..4    : 0x40..0x43
  //  - SAMPLE 1..4  : 0x50..0x53
  static int performancePadNote(int mode, int padIndex) =>
      0x20 + (mode.clamp(0, 3) * 0x10) + padIndex.clamp(0, 3);

  // Control Changes
  static const int jog = 0x10;
  static const int gain = 0x11;
  static const int mid = 0x12;
  static const int low = 0x13;
  static const int volume = 0x14;
  static const int crossfader = 0x15;

  static int channelForDeck(int deck) =>
      deck == 0 ? deckAChannel : deckBChannel;

  static String channelLabel(int channel) => switch (channel & 0x0F) {
    deckAChannel => 'Ch1 (Deck A)',
    deckBChannel => 'Ch2 (Deck B)',
    mixerChannel => 'Ch3 (Mixer)',
    final c => 'Ch${c + 1}',
  };

  static String noteLabel(int note) {
    final n = note & 0x7F;
    if (n >= 0x20 && n <= 0x23) {
      return 'HOT CUE PAD ${n - 0x1F} (0x${n.toRadixString(16).toUpperCase()})';
    }
    if (n >= 0x30 && n <= 0x33) {
      return 'LOOP PAD ${n - 0x2F} (0x${n.toRadixString(16).toUpperCase()})';
    }
    if (n >= 0x40 && n <= 0x43) {
      return 'BEAT PAD ${n - 0x3F} (0x${n.toRadixString(16).toUpperCase()})';
    }
    if (n >= 0x50 && n <= 0x53) {
      return 'SAMPLE PAD ${n - 0x4F} (0x${n.toRadixString(16).toUpperCase()})';
    }
    return switch (n) {
      play => 'PLAY (0x00)',
      cue => 'CUE (0x01)',
      headphoneCue => 'PFL/FONE (0x02)',
      padHotCue => 'MODE HOT CUE (0x10)',
      padLoop => 'MODE LOOP (0x11)',
      padBeat => 'MODE BEAT (0x12)',
      padSample => 'MODE SAMPLE (0x13)',
      _ => 'Note 0x${n.toRadixString(16).padLeft(2, '0').toUpperCase()}',
    };
  }

  static String ccLabel(int cc) => switch (cc & 0x7F) {
    jog => 'JOG (0x10)',
    gain => 'HIGH (0x11)',
    mid => 'MID (0x12)',
    low => 'LOW (0x13)',
    volume => 'VOLUME (0x14)',
    crossfader => 'CROSSFADER (0x15)',
    final c => 'CC 0x${c.toRadixString(16).padLeft(2, '0').toUpperCase()}',
  };
}

class DeckMidiInputRouter {
  void handle(
    MidiMessage message, {
    required ValueChanged<int> onPlayToggle,
    required void Function(int deck, int ticks) onJog,
  }) {
    if (message is NoteOnMessage &&
        message.velocity > 0 &&
        message.note == MidiMap.play &&
        _isDeckChannel(message.channel)) {
      onPlayToggle(message.channel);
      return;
    }

    if (message is CCMessage &&
        message.controller == MidiMap.jog &&
        message.value != 64 &&
        _isDeckChannel(message.channel)) {
      onJog(message.channel, message.value - 64);
    }
  }

  bool _isDeckChannel(int channel) => channel == 0 || channel == 1;
}

/// Evento MIDI disparado pelo controlador (para monitor/debug e envio).
class MidiLogEntry {
  const MidiLogEntry({
    required this.timestamp,
    required this.summary,
    required this.bytes,
    required this.sentToDevice,
  });

  final DateTime timestamp;
  final String summary;
  final List<int> bytes;
  final bool sentToDevice;

  String get hexBytes => bytes
      .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
      .join(' ');
}

/// Envia mensagens MIDI do app para um dispositivo MIDI (ex.: porta USB/BLE
/// que o VirtualDJ enxerga). Todas as chamadas são seguras: se não houver
/// plugin/dispositivo, nada acontece.
class MidiService extends ChangeNotifier {
  MidiService._();

  static final MidiService instance = MidiService._();

  MidiCommand? _midi;
  List<MidiDevice> _devices = const [];
  MidiDevice? _connected;
  String? _error;
  final List<MidiLogEntry> _recentLogs = <MidiLogEntry>[];

  List<MidiDevice> get devices => _devices;
  MidiDevice? get connectedDevice => _connected;
  bool get isConnected => _connected != null;
  String? get lastError => _error;
  List<MidiLogEntry> get recentLogs => List.unmodifiable(_recentLogs);
  MidiLogEntry? get lastLog => _recentLogs.isEmpty ? null : _recentLogs.first;
  Stream<MidiDataReceivedEvent>? get incomingEvents =>
      _command.onMidiDataReceived;

  void clearLogs() {
    _recentLogs.clear();
    notifyListeners();
  }

  MidiCommand get _command => _midi ??= MidiCommand();

  /// Atualiza a lista de dispositivos e conecta no primeiro se ainda não
  /// houver conexão.
  Future<void> refresh({bool autoConnect = true}) async {
    try {
      final found = await _command.devices ?? <MidiDevice>[];
      _devices = List.unmodifiable(found);
      _error = null;
      if (autoConnect && _connected == null && _devices.isNotEmpty) {
        await connect(_devices.first);
        return;
      }
    } catch (e) {
      _error = e.toString();
    }
    notifyListeners();
  }

  Future<void> connect(MidiDevice device) async {
    try {
      await _command.connectToDevice(device);
      _connected = device;
      _error = null;
    } catch (e) {
      _connected = null;
      _error = e.toString();
    }
    notifyListeners();
  }

  void disconnect() {
    final device = _connected;
    if (device == null) return;
    try {
      _command.disconnectDevice(device);
    } catch (_) {}
    _connected = null;
    notifyListeners();
  }

  void _send(List<int> bytes, {required String summary}) {
    final device = _connected;
    final sent = device != null;
    if (device != null) {
      try {
        _command.sendData(Uint8List.fromList(bytes), deviceId: device.id);
      } catch (e) {
        _error = e.toString();
      }
    }
    final entry = MidiLogEntry(
      timestamp: DateTime.now(),
      summary: summary,
      bytes: List.unmodifiable(bytes),
      sentToDevice: sent,
    );
    _recentLogs.insert(0, entry);
    if (_recentLogs.length > 30) {
      _recentLogs.removeRange(30, _recentLogs.length);
    }
    debugPrint(
      '[MIDI] ${entry.summary} | [${entry.hexBytes}] '
      '${sent ? "-> ${device.name}" : "(monitor local)"}',
    );
    notifyListeners();
  }

  void noteOn(int channel, int note, [int velocity = 127]) => _send(
    [0x90 | (channel & 0x0F), note & 0x7F, velocity & 0x7F],
    summary:
        'NOTE ON  ${MidiMap.channelLabel(channel)} • ${MidiMap.noteLabel(note)} vel=$velocity',
  );

  void noteOff(int channel, int note) => _send(
    [0x80 | (channel & 0x0F), note & 0x7F, 0],
    summary:
        'NOTE OFF ${MidiMap.channelLabel(channel)} • ${MidiMap.noteLabel(note)}',
  );

  /// Pressiona e solta uma nota (botão do tipo "toque").
  void tap(int channel, int note) {
    noteOn(channel, note);
    if (_connected == null) return;
    Future<void>.delayed(
      const Duration(milliseconds: 40),
      () => noteOff(channel, note),
    );
  }

  void controlChange(int channel, int controller, int value) => _send(
    [0xB0 | (channel & 0x0F), controller & 0x7F, value & 0x7F],
    summary:
        'CC       ${MidiMap.channelLabel(channel)} • ${MidiMap.ccLabel(controller)} val=${value & 0x7F}',
  );

  /// Envia valor normalizado (0.0 a 1.0) como CC de 0 a 127.
  void controlChangeNormalized(int channel, int controller, double value) =>
      controlChange(channel, controller, (value.clamp(0.0, 1.0) * 127).round());

  /// Jog relativo: [ticks] positivo = horário, negativo = anti-horário.
  void jog(int channel, int ticks) {
    if (ticks == 0) return;
    controlChange(channel, MidiMap.jog, (64 + ticks).clamp(1, 127));
  }
}
