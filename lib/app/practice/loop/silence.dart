/// The one rule for "no sound arrived" (O2-096, O2-116 S14), for the result
/// (`HeardCause`) and for the card during the run (`HearingHintInput`). It
/// imports nothing: the listening engine's files reach it too.
library;

/// Below the smallest step of a 16-bit sample (about -90 dBFS) even when a
/// block holds a single one: no working microphone in a room is this quiet.
/// It only picks the sentence; no note is judged with it.
const double silenceDb = -100;

/// Faint noise is a sound. Nobody measured ([db] null) is not silence.
bool isSilence(double? db) => db != null && db < silenceDb;
