import 'dart:async';

import 'package:flutter/foundation.dart';

import 'midi_bluetooth_port.dart';
import 'midi_keyboard.dart';

enum BluetoothPairingStep {
  idle,

  /// The phone's question or its list is open.
  choosing,

  /// A keyboard was chosen and has not appeared yet.
  connecting,
  denied,
  blocked,
  off,
  unsupported,
  notConnected,
}

/// O2-162: from the tap on "connect a keyboard over Bluetooth" to a keyboard
/// that is there, or to a state with a way on. Without [connect] the phone is
/// never asked for anything.
final class BluetoothPairing extends ChangeNotifier {
  BluetoothPairing(this._port, this._keyboard) {
    _keyboard.sources.addListener(_sourcesChanged);
  }

  /// A chosen keyboard that has not appeared after this time is not coming.
  static const connectLimit = Duration(seconds: 20);

  final MidiBluetoothPort _port;
  final MidiKeyboard _keyboard;

  BluetoothPairingStep _step = BluetoothPairingStep.idle;
  BluetoothPairingStep get step => _step;
  bool get busy =>
      _step == BluetoothPairingStep.choosing ||
      _step == BluetoothPairingStep.connecting;

  /// By name: the id changes when the app was away for a moment.
  List<String> _before = const [];
  Timer? _limit;
  bool _disposed = false;

  Iterable<String> get _connected =>
      _keyboard.sources.value.where((s) => s.bluetooth).map((s) => s.name);

  Future<void> connect() async {
    if (busy || _disposed) return;
    _before = _connected.toList();
    _set(BluetoothPairingStep.choosing);
    try {
      final access = await _port.requestAccess();
      if (_disposed) return;
      if (access != MidiBluetoothAccess.ready) {
        return _set(switch (access) {
          MidiBluetoothAccess.denied => BluetoothPairingStep.denied,
          MidiBluetoothAccess.blocked => BluetoothPairingStep.blocked,
          MidiBluetoothAccess.off => BluetoothPairingStep.off,
          _ => BluetoothPairingStep.unsupported,
        });
      }
      final chosen = await _port.choose();
      // The keyboard may have appeared while the list was still open.
      if (_disposed || _step != BluetoothPairingStep.choosing) return;
      if (!chosen) return _settle();
      _set(BluetoothPairingStep.connecting);
      _limit = Timer(connectLimit, _settle);
    } on Object {
      if (!_disposed) _settle();
    }
  }

  void _sourcesChanged() {
    if (busy &&
        (_connected.length > _before.length ||
            _connected.any((name) => !_before.contains(name)))) {
      _set(BluetoothPairingStep.idle);
    }
  }

  /// The end without a new keyboard. One that was there before is enough.
  void _settle() => _set(
    _connected.isEmpty
        ? BluetoothPairingStep.notConnected
        : BluetoothPairingStep.idle,
  );

  void _set(BluetoothPairingStep next) {
    _limit?.cancel();
    if (_disposed || _step == next) return;
    _step = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _limit?.cancel();
    _keyboard.sources.removeListener(_sourcesChanged);
    if (_step == BluetoothPairingStep.choosing) {
      unawaited(_port.cancelChoose().catchError((Object _) {}));
    }
    super.dispose();
  }
}
