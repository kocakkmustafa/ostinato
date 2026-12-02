import 'dart:async';

import 'package:flutter/foundation.dart';

import 'own_recording.dart';

/// App-start sweep of own-recording leftovers (a crash or force close skips
/// the normal deletes). Returns at once: the sweep runs in the background and
/// never throws, so it cannot delay or break start-up.
void sweepOwnRecordingOnLaunch({
  @visibleForTesting TemporaryRoot? temporaryRoot,
}) => unawaited(OwnRecorder.sweepLeftovers(temporaryRoot: temporaryRoot));
