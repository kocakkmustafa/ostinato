import 'dart:async';
import 'dart:typed_data';

import 'package:ostinato/app/midi/midi_event.dart';
import 'package:ostinato/app/midi/midi_input_port.dart';

/// A keyboard without hardware: plays the part of the phone's MIDI system.
/// Like the native parts it reports nothing while nobody listens.
final class FakeMidiKeyboard implements MidiInputPort {
  int listens = 0;
  int cancels = 0;
  StreamController<MidiInputEvent>? _out;

  bool get isOpen => _out != null;

  @override
  Stream<MidiInputEvent> get events {
    late final StreamController<MidiInputEvent> out;
    out = StreamController(
      sync: true,
      onListen: () {
        listens++;
        _out = out;
        out.add(const MidiInputReady());
      },
      onCancel: () {
        cancels++;
        if (identical(_out, out)) _out = null;
      },
    );
    return out.stream;
  }

  void plug([
    String id = 'kbd',
    String name = 'Test keys',
    bool bluetooth = false,
    String? model,
  ]) => _out?.add(
    MidiSourceConnected(
      MidiSource(id: id, name: name, bluetooth: bluetooth, model: model),
    ),
  );

  /// A keyboard over Bluetooth, after the phone has connected it.
  void appear(String id, {String name = 'Radio keys', String? model}) =>
      plug(id, name, true, model);

  void pullCable(int timeUs, [String id = 'kbd']) =>
      _out?.add(MidiSourceLost(id, timeUs));

  void leaveApp(int timeUs) => _out?.add(MidiInputSuspended(timeUs));

  void returnToApp() => _out?.add(const MidiInputReady());

  /// The phone ends the stream without a fault.
  void end() => _out?.close();

  void fail() => _out?.addError(StateError('no MIDI on this phone'));

  void send(int timeUs, List<int> bytes, [String id = 'kbd']) =>
      _out?.add(MidiBytes(id, timeUs, Uint8List.fromList(bytes)));

  void press(
    int note,
    int timeUs, {
    int velocity = 80,
    int channel = 0,
    String id = 'kbd',
  }) => send(timeUs, [0x90 | channel, note, velocity], id);

  void release(int note, int timeUs, {int channel = 0, String id = 'kbd'}) =>
      send(timeUs, [0x80 | channel, note, 0], id);
}
