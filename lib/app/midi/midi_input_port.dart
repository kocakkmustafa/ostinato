import 'package:flutter/services.dart';

import '../ostinato_release_policy.dart';
import 'midi_event.dart';

/// O2-161: what the phone reports about keyboards, before any meaning.
sealed class MidiInputEvent {
  const MidiInputEvent();
}

/// The system is listening (again); the sources that exist follow.
final class MidiInputReady extends MidiInputEvent {
  const MidiInputReady();
}

/// The app left the foreground: every source is closed until the next
/// [MidiInputReady].
final class MidiInputSuspended extends MidiInputEvent {
  const MidiInputSuspended(this.timeUs);

  final int timeUs;
}

final class MidiSourceConnected extends MidiInputEvent {
  const MidiSourceConnected(this.source);

  final MidiSource source;
}

final class MidiSourceLost extends MidiInputEvent {
  const MidiSourceLost(this.sourceId, this.timeUs);

  final String sourceId;
  final int timeUs;
}

final class MidiBytes extends MidiInputEvent {
  const MidiBytes(this.sourceId, this.timeUs, this.bytes);

  final String sourceId;
  final int timeUs;
  final Uint8List bytes;
}

/// Listening to [events] opens the keyboards, cancelling closes them. An
/// error on the stream means that this phone gives no keyboard input.
abstract interface class MidiInputPort {
  Stream<MidiInputEvent> get events;
}

/// `ios/Runner/MidiInput.swift` and `MidiInput.kt`.
final class PlatformMidiInputPort implements MidiInputPort {
  const PlatformMidiInputPort({
    this.bluetooth = ostinatoMidiBluetoothAvailable,
  });

  /// O2-162: while false the phone reports keyboards on a cable only, also
  /// when another app has connected one over Bluetooth. Listening never asks
  /// for a permission.
  final bool bluetooth;

  static const channel = EventChannel('com.yulalab.ostinato/midi_input');

  @override
  Stream<MidiInputEvent> get events => channel
      .receiveBroadcastStream({'bluetooth': bluetooth})
      .map(midiInputEventFromWire);
}

/// Throws [FormatException] for anything the native parts do not send.
MidiInputEvent midiInputEventFromWire(Object? wire) => switch (wire) {
  {'type': 'ready'} => const MidiInputReady(),
  {'type': 'suspended', 'timeUs': final int t} => MidiInputSuspended(t),
  {
    'type': 'connected',
    'id': final String id,
    'name': final String name,
    'bluetooth': final bool bluetooth,
  }
      when (wire['model'] is String?) =>
    MidiSourceConnected(
      MidiSource(
        id: id,
        name: name.trim().isEmpty ? '' : name,
        bluetooth: bluetooth,
        // Sent only for a keyboard without a name.
        model: wire['model'] as String?,
      ),
    ),
  {'type': 'lost', 'id': final String id, 'timeUs': final int t} =>
    MidiSourceLost(id, t),
  {
    'type': 'bytes',
    'id': final String id,
    'timeUs': final int t,
    'bytes': final Uint8List bytes,
  } =>
    MidiBytes(id, t, bytes),
  _ => throw const FormatException('Unknown MIDI input event'),
};
