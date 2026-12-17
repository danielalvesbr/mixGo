import 'package:flutter_midi_command/flutter_midi_command_messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixgo/services/midi_service.dart';

void main() {
  test('routes PLAY notes to the correct deck toggle', () {
    final router = DeckMidiInputRouter();
    final playDecks = <int>[];
    final jogEvents = <(int, int)>[];

    router.handle(
      NoteOnMessage(channel: 0, note: MidiMap.play, velocity: 127),
      onPlayToggle: playDecks.add,
      onJog: (deck, ticks) => jogEvents.add((deck, ticks)),
    );
    router.handle(
      NoteOnMessage(channel: 1, note: MidiMap.play, velocity: 0),
      onPlayToggle: playDecks.add,
      onJog: (deck, ticks) => jogEvents.add((deck, ticks)),
    );
    router.handle(
      NoteOnMessage(channel: 2, note: MidiMap.play, velocity: 127),
      onPlayToggle: playDecks.add,
      onJog: (deck, ticks) => jogEvents.add((deck, ticks)),
    );

    expect(playDecks, [0]);
    expect(jogEvents, isEmpty);
  });

  test('decodes relative JOG values per deck and ignores the center value', () {
    final router = DeckMidiInputRouter();
    final playDecks = <int>[];
    final jogEvents = <(int, int)>[];

    for (final message in [
      CCMessage(channel: 0, controller: MidiMap.jog, value: 66),
      CCMessage(channel: 1, controller: MidiMap.jog, value: 60),
      CCMessage(channel: 0, controller: MidiMap.jog, value: 64),
      CCMessage(channel: 2, controller: MidiMap.jog, value: 70),
    ]) {
      router.handle(
        message,
        onPlayToggle: playDecks.add,
        onJog: (deck, ticks) => jogEvents.add((deck, ticks)),
      );
    }

    expect(jogEvents, [(0, 2), (1, -4)]);
    expect(playDecks, isEmpty);
  });
}
