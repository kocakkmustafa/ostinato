import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/screens/review_screen.dart';

/// O-070: a session without one readable frame says so; it is never shown as
/// a measured zero. (O2-078: the share and the verdict words are gone with the
/// live scoring path, so only this difference is left to hold.)
void main() {
  test('no readable frame is "nothing readable", one frame is not', () {
    const none = SessionSummary(
      elapsedSeconds: 30,
      sampleCount: 0,
      outCount: 0,
    );
    const some = SessionSummary(
      elapsedSeconds: 30,
      sampleCount: 1,
      outCount: 1,
    );
    expect(none.nothingReadable, isTrue);
    expect(some.nothingReadable, isFalse);
  });
}
