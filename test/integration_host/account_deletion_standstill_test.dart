import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:motion_account/motion_account.dart';

import '../../integration_test/journeys/account_journey.dart';
import '../../integration_test/support/journey.dart';
import 'support/host_platform.dart';

/// The account deletion on a device that gets no turn for longer than the five
/// seconds Core gives the record of the last confirmation. The clear of the
/// file itself takes milliseconds, so the server has to be asked.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  useFreshInstall();

  journey('account deletion while the app stands still', (j) async {
    late _StandsStill store;
    j.confirmations = (own) => store = _StandsStill(own);
    await deleteAccount(j);
    expect(store.stood, isTrue, reason: 'control');
  });
}

/// The app's own store; the whole app stands still once, when the clear of a
/// written record begins.
class _StandsStill implements MotionLastConfirmationStore {
  _StandsStill(this._own);

  final MotionLastConfirmationStore _own;
  bool _written = false;
  bool stood = false;

  @override
  Future<MotionLastConfirmation?> read() => _own.read();
  @override
  Future<void> write(MotionLastConfirmation confirmation) {
    _written = true;
    return _own.write(confirmation);
  }

  @override
  Future<void> clear() {
    if (_written && !stood) {
      stood = true;
      sleep(const Duration(milliseconds: 5500));
    }
    return _own.clear();
  }
}
