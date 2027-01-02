/// Listening for the violin: a pitch track, intonation in cents, and where the
/// bow starts, the note changes under one bow, or the finger slides.
///
/// Engine only and offline: it takes a finished buffer. No lesson, screen or
/// release switch uses it yet. It is a separate entry point, so the libraries
/// that judge other courses are untouched.
///
/// Measured limits: `docs/research/violin-listening-engine.md`.
library;

export 'src/violin/violin_intonation.dart';
export 'src/violin/violin_pitch_track.dart';
export 'src/violin/violin_starts.dart';
