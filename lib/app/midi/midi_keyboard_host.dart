import 'package:flutter/widgets.dart';

import '../ostinato_release_policy.dart';
import '../trial_build.dart';
import 'midi_bluetooth_port.dart';
import 'midi_input_port.dart';
import 'midi_keyboard.dart';

/// O2-161: owns the app's one [MidiKeyboard]. While
/// [ostinatoMidiKeyboardAvailable] is false it makes none, so no screen can
/// reach a keyboard and the phone's MIDI system is never touched. While true
/// the keyboard is there but stays off until a screen starts it. Bluetooth
/// needs [ostinatoMidiBluetoothAvailable] as well (O2-162).
class MidiKeyboardHost extends StatefulWidget {
  const MidiKeyboardHost({
    super.key,
    this.available = ostinatoMidiKeyboardAvailable || ostinatoTrialBuild,
    this.port = const PlatformMidiInputPort(),
    this.bluetooth = ostinatoMidiBluetoothAvailable
        ? const PlatformMidiBluetoothPort()
        : null,
    required this.child,
  });

  final bool available;
  final MidiInputPort port;
  final MidiBluetoothPort? bluetooth;
  final Widget child;

  /// Null while the keyboard is switched off.
  static MidiKeyboard? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_MidiKeyboardScope>()
      ?.keyboard;

  /// Null while the keyboard or its Bluetooth part is switched off.
  static MidiBluetoothPort? bluetoothOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_MidiKeyboardScope>()
      ?.bluetooth;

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
  Widget build(BuildContext context) => _MidiKeyboardScope(
    keyboard: _keyboard,
    bluetooth: _keyboard == null ? null : widget.bluetooth,
    child: widget.child,
  );
}

class _MidiKeyboardScope extends InheritedWidget {
  const _MidiKeyboardScope({
    required this.keyboard,
    required this.bluetooth,
    required super.child,
  });

  final MidiKeyboard? keyboard;
  final MidiBluetoothPort? bluetooth;

  @override
  bool updateShouldNotify(_MidiKeyboardScope old) =>
      keyboard != old.keyboard || bluetooth != old.bluetooth;
}
