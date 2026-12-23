import 'dart:async';

import 'package:flutter/foundation.dart';

import 'midi_byte_parser.dart';
import 'midi_event.dart';
import 'midi_input_port.dart';

enum MidiKeyboardStatus {
  off,
  listening,

  /// The app is in the background; it listens again by itself on return.
  suspended,

  /// This phone gives no keyboard input. [MidiKeyboard.start] may be retried.
  unavailable,
}

/// O2-161: turns what the phone reports into note on and note off, and makes
/// sure that no note stays on.
///
/// A held key is remembered here until it is released. When the
/// connection breaks, the app leaves, the keyboard resets or falls silent, or listening
/// stops, every held key gets its note off at once, with the cause. A key that
/// is still down when a keyboard connects or the app returns stays unknown:
/// its late release is dropped.
final class MidiKeyboard {
  MidiKeyboard(this._port);

  /// A keyboard that sends "active sensing" repeats it at least every 300 ms
  /// (MIDI 1.0). Longer than that here, because the app itself may be late.
  static const silenceLimit = Duration(seconds: 1);

  final MidiInputPort _port;
  final _events = StreamController<MidiKeyEvent>.broadcast();
  final _status = ValueNotifier(MidiKeyboardStatus.off);
  final _sources = ValueNotifier<List<MidiSource>>(const []);
  final _open = <String, _OpenSource>{};
  final _users = Set<Object>.identity();
  StreamSubscription<MidiInputEvent>? _subscription;

  Stream<MidiKeyEvent> get events => _events.stream;
  ValueListenable<MidiKeyboardStatus> get status => _status;
  ValueListenable<List<MidiSource>> get sources => _sources;

  /// There is one keyboard for the whole app. It listens as long as at least
  /// one [user] (usually the State of a screen) needs it, so a screen that
  /// goes does not silence the one that came. Starting again after
  /// [MidiKeyboardStatus.unavailable] is a new try.
  void start(Object user) {
    if (_events.isClosed) return;
    _users.add(user);
    if (_subscription != null) return;
    _subscription = _port.events.listen(
      _receive,
      onError: (Object _, StackTrace _) => _fail(),
      onDone: _fail,
    );
    _status.value = MidiKeyboardStatus.listening;
  }

  /// [user] needs the keyboard no longer. The last one closes it; the note off
  /// of every held key is then on its way.
  void stop(Object user) {
    if (_users.remove(user) && _users.isEmpty) _stop();
  }

  void _stop() {
    _cancel();
    _status.value = MidiKeyboardStatus.off;
    _closeAll(MidiReleaseCause.stopped);
  }

  void dispose() {
    if (_events.isClosed) return;
    _users.clear();
    _stop();
    unawaited(_events.close());
    _status.dispose();
    _sources.dispose();
  }

  // The status always changes first: a listener that answers to the closing
  // sources with start or stop then has the last word.
  void _receive(MidiInputEvent event) {
    switch (event) {
      case MidiInputReady():
        _status.value = MidiKeyboardStatus.listening;
        _closeAll(MidiReleaseCause.stopped);
      case MidiInputSuspended(:final timeUs):
        _status.value = MidiKeyboardStatus.suspended;
        _closeAll(MidiReleaseCause.appLeft, timeUs);
      case MidiSourceConnected(:final source):
        _close(source.id, MidiReleaseCause.sourceLost);
        _open[source.id] = _OpenSource(source, _emit);
        _publishSources();
      case MidiSourceLost(:final sourceId, :final timeUs):
        _close(sourceId, MidiReleaseCause.sourceLost, timeUs);
        _publishSources();
      case MidiBytes(:final sourceId, :final timeUs, :final bytes):
        _open[sourceId]?.receive(timeUs, bytes);
    }
  }

  void _fail() {
    _cancel();
    _status.value = MidiKeyboardStatus.unavailable;
    _closeAll(MidiReleaseCause.stopped);
  }

  void _cancel() {
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) unawaited(subscription.cancel());
  }

  void _close(String id, MidiReleaseCause cause, [int? timeUs]) =>
      _open.remove(id)?.close(cause, timeUs);

  void _closeAll(MidiReleaseCause cause, [int? timeUs]) {
    for (final id in _open.keys.toList()) {
      _close(id, cause, timeUs);
    }
    _publishSources();
  }

  void _publishSources() {
    final now = [for (final s in _open.values) s.source];
    if (!listEquals(now, _sources.value)) {
      _sources.value = List.unmodifiable(now);
    }
  }

  void _emit(MidiKeyEvent event) {
    if (!_events.isClosed) _events.add(event);
  }
}

typedef _Key = ({int channel, int note});

/// One connected source: its byte state, held keys and pedals.
final class _OpenSource {
  _OpenSource(this.source, this._emit);

  final MidiSource source;
  final void Function(MidiKeyEvent) _emit;
  final _held = <_Key>{};
  final _pedals = <int>{};
  int _timeUs = 0;
  Timer? _silence;

  late final _parser = MidiByteParser(
    onChannelMessage: _message,
    onSystemReset: () => _releaseAll(MidiReleaseCause.keyboardReset),
  );

  void receive(int timeUs, Uint8List bytes) {
    _advance(timeUs);
    if (_silence != null || bytes.contains(0xFE)) _watchSilence();
    _parser.add(bytes);
  }

  void close(MidiReleaseCause cause, int? timeUs) {
    _silence?.cancel();
    if (timeUs != null) _advance(timeUs);
    _releaseAll(cause);
  }

  void _advance(int timeUs) {
    if (timeUs > _timeUs) _timeUs = timeUs;
  }

  void _watchSilence() {
    _silence?.cancel();
    _silence = Timer(MidiKeyboard.silenceLimit, () {
      // A second, empty turn: after a stall of the app the timer runs before
      // the bytes that already wait.
      _silence = Timer(const Duration(milliseconds: 100), () {
        _silence = null;
        _releaseAll(MidiReleaseCause.silent);
      });
    });
  }

  void _message(int status, int data1, int data2) {
    final channel = status & 0x0F;
    switch (status & 0xF0) {
      case 0x90 when data2 > 0:
        final key = (channel: channel, note: data1);
        _release(key, MidiReleaseCause.restruck);
        _held.add(key);
        _emit(
          MidiNoteOn(
            sourceId: source.id,
            timeUs: _timeUs,
            channel: channel,
            note: data1,
            velocity: data2,
          ),
        );
      case 0x80 || 0x90:
        _release((channel: channel, note: data1), MidiReleaseCause.played);
      case 0xB0 when data1 == 64:
        _pedal(channel, data2 >= 64, MidiReleaseCause.played);
      case 0xB0 when data1 == 121:
        _pedal(channel, false, MidiReleaseCause.keyboardReset);
      // All sound off, all notes off, and the mode messages that imply it.
      // They say nothing about the pedal: the foot may still be down.
      case 0xB0 when data1 == 120 || data1 >= 123:
        for (final key in _held.toList()) {
          if (key.channel == channel) {
            _release(key, MidiReleaseCause.keyboardReset);
          }
        }
    }
  }

  void _pedal(int channel, bool down, MidiReleaseCause cause) {
    if (!(down ? _pedals.add(channel) : _pedals.remove(channel))) return;
    _emit(
      MidiPedal(
        sourceId: source.id,
        timeUs: _timeUs,
        channel: channel,
        down: down,
        cause: cause,
      ),
    );
  }

  void _release(_Key key, MidiReleaseCause cause) {
    if (!_held.remove(key)) return;
    _emit(
      MidiNoteOff(
        sourceId: source.id,
        timeUs: _timeUs,
        channel: key.channel,
        note: key.note,
        cause: cause,
      ),
    );
  }

  void _releaseAll(MidiReleaseCause cause) {
    for (final key in _held.toList()) {
      _release(key, cause);
    }
    for (final channel in _pedals.toList()) {
      _pedal(channel, false, cause);
    }
  }
}
