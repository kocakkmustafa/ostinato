import 'package:flutter/widgets.dart';

import '../ostinato_release_policy.dart';
import 'midi_input_port.dart';
import 'midi_keyboard.dart';

/// O2-161: owns the app's one [MidiKeyboard]. While
/// [ostinatoMidiKeyboardAvailable] is false it makes none, so no screen can
/// reach a keyboard and the phone's MIDI system is never touched. While true
/// the keyboard is there but stays off until a screen starts it.
class MidiKeyboardHost extends StatefulWidget {
  const MidiKeyboardHost({
    super.key,
    this.available = ostinatoMidiKeyboardAvailable,
    this.port = const PlatformMidiInputPort(),
    required this.child,
  });

  final bool available;
  final MidiInputPort port;
  final Widget child;

  /// Null while the keyboard is switched off.
  static MidiKeyboard? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_MidiKeyboardScope>()
      ?.keyboard;

  @override
  State<MidiKeyboardHost> createState() => _MidiKeyboardHostState();
}

class _MidiKeyboardHostState extends State<MidiKeyboardHost> {
  late final MidiKeyboard? _keyboard = widget.available
      ? MidiKeyboard(widget.port)
      : null;

  @override
  void dispose() {
    _keyboard?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _MidiKeyboardScope(keyboard: _keyboard, child: widget.child);
}

class _MidiKeyboardScope extends InheritedWidget {
  const _MidiKeyboardScope({required this.keyboard, required super.child});

  final MidiKeyboard? keyboard;

  @override
  bool updateShouldNotify(_MidiKeyboardScope old) => keyboard != old.keyboard;
}
