import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import '../../integration_test/screen_journeys.dart' as suite;
import '../support/piano_rig.dart' show loadHostKeyJudge;
import 'support/host_platform.dart';

/// Device-free run of `integration_test/screen_journeys.dart`: the same
/// journeys on every pull request, without pictures.
void main() {
  // The app finds its judge in the package; here it is the one built for the
  // host.
  setUpAll(loadHostKeyJudge);
  tearDownAll(RustLib.dispose);
  useFreshInstall();
  suite.main();
}
