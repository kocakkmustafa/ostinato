// OST-080 dilim 2: Rust-backed ear review scheduler. The FSRS maths lives in
// Rust (`srs_schedule`, K-122); this file only loads the bridge once and
// treats anything that comes out of the Rust boundary (error, panic, load
// failure) as "no answer" (`null`), counting those fallbacks. Same pattern as
// `rust_audio_analyzer.dart`. Nothing here logs, stores or sends anything.
import 'package:ostinato/src/rust/api.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import 'ear_review_schedule.dart';

/// Loads the Rust bridge. Throws when it cannot (missing library, ABI skew).
typedef EarReviewRustLoader = Future<void> Function();

/// `RustLib` is process-global and refuses a second `init`; an instance that
/// is already initialised is a success, not a load failure.
Future<void> _defaultLoader() async {
  // ignore: invalid_use_of_internal_member
  if (RustLib.instance.initialized) return;
  await RustLib.init();
}

/// [EarReviewScheduler] backed by the Rust FSRS bridge.
final class RustEarReviewScheduler implements EarReviewScheduler {
  RustEarReviewScheduler({EarReviewRustLoader? loader})
    : _loader = loader ?? _defaultLoader;

  final EarReviewRustLoader _loader;
  Future<bool>? _loaded;
  int _fallbackCount = 0;

  @override
  int get fallbackCount => _fallbackCount;

  Future<bool> _ensureLoaded() => _loaded ??= _load();

  Future<bool> _load() async {
    try {
      await _loader();
      return true;
    } on Object {
      return false;
    }
  }

  @override
  Future<double?> retrievabilityNow(EarReviewInput input) async {
    if (await _ensureLoaded()) {
      try {
        return srsSchedule(
          reviews: [
            for (final s in input.steps)
              SrsReview(rating: s.rating, elapsedDays: s.elapsedDays),
          ],
          daysSinceLast: input.daysSinceLast,
          desiredRetention: earReviewDesiredRetention,
        ).retrievabilityNow;
      } on Object {
        // Rust error or panic = no answer; fall through to the counter.
      }
    }
    _fallbackCount++;
    return null;
  }
}

/// Shared product scheduler: the bridge is loaded once per process.
final EarReviewScheduler defaultEarReviewScheduler = RustEarReviewScheduler();
