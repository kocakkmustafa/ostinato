import 'package:ostinato/app/voice/ear_singing.dart';
import 'package:ostinato/app/voice/voice_state.dart';

/// The age answer of the ear course, kept in memory.
final class EarSingingRig {
  EarSingingRig({
    this.kept = const VoiceState(),
    this.account,
    this.restricted = false,
  });

  VoiceState kept;

  /// What the account knows; a future that never ends is a phone offline.
  final Future<bool?> Function()? account;
  final bool restricted;
  int writes = 0;

  EarSinging call() => EarSinging(
    load: () async => kept,
    update: (change) async {
      writes++;
      return kept = change(kept);
    },
    accountAdult: account ?? () async => null,
    restricted: () async => restricted,
  );
}

/// The page of somebody who has said yes: the sung lesson as it is written.
EarSinging adultSings() =>
    EarSingingRig(kept: const VoiceState(adult: true)).call();
