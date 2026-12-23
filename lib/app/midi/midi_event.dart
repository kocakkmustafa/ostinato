/// O2-161: what the app may learn from a keyboard on a cable. Pure data.
library;

/// Why a key or the pedal went up.
enum MidiReleaseCause {
  /// The player let go. Only this one may be judged as a note length.
  played,

  /// The same key was struck again without a release in between.
  restruck,

  /// The keyboard said "all notes off" or reset itself.
  keyboardReset,

  /// The keyboard fell silent although it promised to keep reporting.
  silent,

  /// The cable was pulled or the keyboard was switched off.
  sourceLost,

  /// The app went to the background.
  appLeft,

  /// The app itself stopped listening, or the system reported a fault.
  stopped;

  bool get isPlayed => this == played;
}

/// One output of a connected keyboard. A keyboard with two outputs is two
/// sources; [id] is only valid until the source is lost.
final class MidiSource {
  const MidiSource({required this.id, required this.name});

  final String id;

  /// The keyboard's own name; may be empty.
  final String name;

  @override
  bool operator ==(Object other) =>
      other is MidiSource && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);
}

/// Every note on is followed by exactly one note off of the same source,
/// channel and note, whatever happens to the cable or the app.
sealed class MidiKeyEvent {
  const MidiKeyEvent({required this.sourceId, required this.timeUs});

  final String sourceId;

  /// Microseconds on the clock the microphone frames are stamped with. Never
  /// earlier than the event before it from the same source. For an end the
  /// keyboard did not send itself this is the last moment that is known.
  final int timeUs;
}

final class MidiNoteOn extends MidiKeyEvent {
  const MidiNoteOn({
    required super.sourceId,
    required super.timeUs,
    required this.channel,
    required this.note,
    required this.velocity,
  });

  /// 0 to 15.
  final int channel;

  /// 0 to 127, 60 is middle C.
  final int note;

  /// 1 to 127.
  final int velocity;
}

final class MidiNoteOff extends MidiKeyEvent {
  const MidiNoteOff({
    required super.sourceId,
    required super.timeUs,
    required this.channel,
    required this.note,
    required this.cause,
  });

  final int channel;
  final int note;
  final MidiReleaseCause cause;
}

/// The sustain pedal. Sent only when it changes.
final class MidiPedal extends MidiKeyEvent {
  const MidiPedal({
    required super.sourceId,
    required super.timeUs,
    required this.channel,
    required this.down,
    this.cause = MidiReleaseCause.played,
  });

  final int channel;
  final bool down;

  /// Meaningful when [down] is false.
  final MidiReleaseCause cause;
}
