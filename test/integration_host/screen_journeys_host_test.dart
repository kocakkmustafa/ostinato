import '../../integration_test/screen_journeys.dart' as suite;
import 'support/host_platform.dart';

/// Device-free run of `integration_test/screen_journeys.dart`: the same
/// journeys on every pull request, without pictures.
void main() {
  useFreshInstall();
  suite.main();
}
