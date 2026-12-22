import '../../integration_test/guitar_course_smoke_test.dart' as suite;
import 'support/host_platform.dart';

/// Device-free run of `integration_test/guitar_course_smoke_test.dart`: the same
/// test bodies, on every PR. It does not replace the device run (H1).
void main() {
  useFreshInstall();
  suite.main();
}
