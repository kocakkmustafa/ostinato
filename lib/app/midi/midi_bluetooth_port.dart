import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// O2-162: whether a keyboard can be searched for over Bluetooth now.
enum MidiBluetoothAccess {
  ready,

  /// Refused this time; the phone may be asked again.
  denied,

  /// Refused for good: only the phone's settings can change it.
  blocked,

  /// Bluetooth is switched off on the phone.
  off,

  /// This phone or this system version cannot do it.
  unsupported,
}

/// The phone's own way to find a Bluetooth keyboard. The notes of a connected
/// one arrive on the same `MidiInputPort` as those of a cable.
abstract interface class MidiBluetoothPort {
  /// May show the phone's permission question, so it is called only after the
  /// person tapped "connect a keyboard over Bluetooth".
  Future<MidiBluetoothAccess> requestAccess();

  /// Opens the phone's own list of keyboards. True when one was chosen.
  Future<bool> choose();

  /// The page that called [choose] is gone.
  Future<void> cancelChoose();

  /// Keyboards this app may connect again without the list. Always 0 on iOS,
  /// where the phone's own list does this.
  Future<int> pairedCount();
  Future<void> forgetPaired();
}

/// `ios/Runner/MidiBluetooth.swift` and `AndroidMidiBluetooth.kt`.
final class PlatformMidiBluetoothPort implements MidiBluetoothPort {
  const PlatformMidiBluetoothPort({
    this.requestConnectPermission = _requestConnect,
  });

  static const channel = MethodChannel('com.yulalab.ostinato/midi_bluetooth');

  /// Android 12 and later: "nearby devices" for connecting. Never the
  /// location, never the right to search: the system's own list searches.
  final Future<PermissionStatus> Function() requestConnectPermission;

  static Future<PermissionStatus> _requestConnect() =>
      Permission.bluetoothConnect.request();

  @override
  Future<MidiBluetoothAccess> requestAccess() async {
    var answer = await channel.invokeMethod<String>('requestAccess');
    if (answer == 'needsPermission') {
      final status = await requestConnectPermission();
      if (status.isPermanentlyDenied || status.isRestricted) {
        return MidiBluetoothAccess.blocked;
      }
      if (!status.isGranted) return MidiBluetoothAccess.denied;
      answer = await channel.invokeMethod<String>('requestAccess');
    }
    return MidiBluetoothAccess.values.asNameMap()[answer] ??
        MidiBluetoothAccess.unsupported;
  }

  @override
  Future<bool> choose() async =>
      await channel.invokeMethod<bool>('choose') ?? false;

  @override
  Future<void> cancelChoose() => channel.invokeMethod<void>('cancelChoose');

  @override
  Future<int> pairedCount() async =>
      await channel.invokeMethod<int>('pairedCount') ?? 0;

  @override
  Future<void> forgetPaired() => channel.invokeMethod<void>('forgetPaired');
}
