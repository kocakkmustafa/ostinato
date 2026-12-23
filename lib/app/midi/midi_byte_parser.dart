import 'dart:typed_data';

/// O2-161: splits the MIDI 1.0 byte stream of ONE source into messages.
///
/// The systems may hand over several messages at once, half a message, or a
/// real-time byte in the middle of another message, so the state lives across
/// calls. System exclusive data is skipped.
final class MidiByteParser {
  MidiByteParser({required this.onChannelMessage, required this.onSystemReset});

  /// [data2] is 0 for messages with one data byte.
  final void Function(int status, int data1, int data2) onChannelMessage;
  final void Function() onSystemReset;

  /// 0 while data bytes have no owner (after start, or system messages).
  int _status = 0;
  int? _data1;

  void add(Uint8List bytes) {
    for (final b in bytes) {
      if (b >= 0xF8) {
        // Real-time bytes stand alone and never disturb a message.
        if (b == 0xFF) {
          _status = 0;
          _data1 = null;
          onSystemReset();
        }
      } else if (b >= 0x80) {
        _status = b < 0xF0 ? b : 0;
        _data1 = null;
      } else {
        _data(b);
      }
    }
  }

  void _data(int b) {
    if (_status == 0) return;
    final kind = _status & 0xF0;
    if (kind == 0xC0 || kind == 0xD0) {
      onChannelMessage(_status, b, 0);
      return;
    }
    final first = _data1;
    if (first == null) {
      _data1 = b;
      return;
    }
    _data1 = null; // The status stays: the next message may leave it out.
    onChannelMessage(_status, first, b);
  }
}
