# How the app can hear the lessons it does not check today

Study only (2027-01-02, on `main` at 256ac5fc). No lesson or code changed. Piano is
left out. `TABLE.md` has one line per lesson and the counts at the end.

## What "unchecked" means here
A lesson or test that `tool/count_practicable.py` does not count, for guitar, ear and
singing: 461 of 585 files (164 guitar, 57 ear, 240 singing; piano is not among them). That
count only knows the measured practice loop, so the table also says what the app
checks in another way.

## Findings
1. **81 lessons need nothing:** their questions are answered on screen, the tuner
   checks them, or a test runs in parts (package A).
2. **161 lessons have no check of any kind:** 130 guitar, 31 singing, no ear lesson.
3. **Singing is compared but mostly without a verdict for higher voices.** The voice
   reader is proven for low notes (under E3) and short middle notes only
   (`tool/voice_pilot/LIMITS.md`, `voiceProven` in `voice_judge.dart`). In 149 singing
   lessons every written note lasts 0.5 s or longer at the opening tempo, so a verdict
   can only come for a low voice. The app says "mostly low ones" and lets the person
   mark the rest. Widening the proof (package C7) moves more than any lesson data.
4. **Lesson data alone does little:** 8 lessons (D1: 4 guitar, 4 singing). 25 chord or
   barre lessons (D2) need lesson data after one measurement on recordings with
   ringing strings. No ear lesson is in either.
5. **Guitar's biggest group is strumming (C1, 48):** only timing could be checked, never
   the chord, and no test shows strum beginnings are found. Whether a timing-only check
   may count, and its screen sentence, is the founder's choice.

## Judges that exist today, and the test that shows each
| Way | Judge | Test | Limit |
|---|---|---|---|
| single note | `practice_judge.dart`, `GuitarNoteVerifier` | `test/practice_judge_test.dart` ("the expected note is correct") | synthetic string in the test; no ringing neighbour strings |
| rhythm | onset timing in `practice_rhythm.dart` | `test/practice_rhythm_test.dart` ("plucked open string on every beat passes the S1 gate") | single plucked notes; not strums, not a voice |
| clap | the same onset timing on clapping lines | `test/ear_clap_practice_test.dart` (lines are runnable), `test/test_flow_test.dart` (parts) | no recorded claps in these tests |
| screen answer | `drill_session.dart`, Rust rounds for singing | `test/drill_screen_test.dart`, `test/voice_drill_test.dart` | none for this purpose |
| tuner (single note) | tuner | `test/tuner_screen_test.dart` | tuning only |
| sung pitch | `judgeVoice` in `voice_judge.dart` | `test/o2_155_voice_rules_test.dart`, `test/voice_not_measured_test.dart` | proven note classes only; no note beginnings |

## Work packages
Letters and sizes: end of `TABLE.md`. The way "self-check" (48) is what a lesson is today;
19 C2 and 5 C9 rows among them could change with new code, 24 rows (S) stay. Suggested order:
- ORD-OSTINATO-109 (guitar and ear, lesson data): D1 (4) now; D2 (25) only after the
  ringing-string measurement. D2 also changes `engineSteps` (A4 to A2), so the port in
  `tool/count_practicable.py` and both pinned numbers move. Ear has nothing here.
- ORD-OSTINATO-110 (singing, lesson data): D1 (4).
- ORD-OSTINATO-070: C7 first (196 singing lessons), then C6 (13 ear), C3, C1, C2,
  C4, C5, C8, C9. S (24) stays a self-check; the reason is on each line.

## Not tested
Nothing was played or sung. The ways marked "new code" are not proven possible. The
lessons were sorted by rules on the lesson files and by hand (`build.py`); the task
sentences were read in short form, not every lesson in full.

## Run again
`python3 docs/research/course-hearing/build.py` then `.../check.py`. `app_today.json`
is the app's own classification (`dump_app_today.dart.txt`); write it again when
lessons or the course code change.
