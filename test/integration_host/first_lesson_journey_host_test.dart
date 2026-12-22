import '../../integration_test/first_lesson_journey_test.dart' as suite;
import 'support/host_platform.dart';

/// Device-free run of `integration_test/first_lesson_journey_test.dart`: the same
/// test bodies, on every PR. It does not replace the device run (H1).
void main() {
  useFreshInstall();
  suite.main(boot: bootOnHost);
}
