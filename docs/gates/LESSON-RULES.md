# Lesson rules and module gates: which test holds which rule

O2-116, conditions P2 and P17 of the 2.0 final check. Read on 2026-12-23 at `cb134ffc`. A rule counts as held when a test is red on a broken example, not only green on today's lessons. **Without a broken example:** the sources of guitar works and three rows of section 3 (five answer tables, two choices, order of answers); they compare today's lessons with a list written by hand. All tests named here run in CI (`gates-app`, `gates-static`, the Rust ones in `rust-r0-check`).

## 1. Rules of the lesson reader

`lib/app/curriculum/v1_lesson.dart` refuses a file with one of its named reasons. `test/lesson_parse_vectors_test.dart`, "every reason in the source has a case", reads the reasons out of the source and asks for a broken file for each in `rust/parity/fixtures/lesson_parse.v1.json`; the Rust reader gives the same answers (`rust/parity/tests/r6_lesson.rs`). A new reason without a broken file is red, so this part needs no list by hand.

## 2. Rules over the whole set of lessons

| Rule | Test on the real lessons | Broken example |
|---|---|---|
| No two lessons with one id; id, file name and folder agree | `test/content_truth_guard_test.dart`, "every id equals its path…" | same file, "bites: wrong id, wrong folder, duplicate, missing marker, loop" |
| A prerequisite exists; no loop | same file, "prerequisites exist and never loop" | same |
| No unit that nobody can open | `test/o2_092_r1_reachability_test.dart` (plays both courses through) and `test/o2_116_lesson_content_rules_test.dart` | `o2_116…`, "bites: a lesson nobody can reach" |
| No free lesson behind a paid one | `test/o2_116_lesson_content_rules_test.dart` | same file, "bites: a free lesson behind a paid one" |
| Bars are full, in lines with a written time signature that the microphone judges | same file | same file, "bites: a bar that is too short or too long" |
| Every judged guitar note lies on the guitar | same file; two named exceptions, harmonics and drop D | same file, "bites: a note that is not on the guitar" |
| Only sounds the app makes itself | reader rule "Unknown reference audio kind" | section 1, and `test/v1_lesson_content_test.dart`, "a recorded reference" |
| Every part of a test with sections can run (`ear-s1-test`, `ear-s2-test`, `ear-s2-m08-06`, and the five guitar tests, whose parts the learner checks) | `test/content_truth_guard_test.dart`, "parts: runnable, supported…" | same file, "bites: stuck test, unsupported drill…" |
| A test can be taken from the start and gone on with where parts are missing | `test/test_flow_test.dart` (going on: `ear-s2-m08-06`); `test/o2_116_own_check_test.dart` (the five guitar tests) | - |
| Placeholders are the same in every language | the catalogue loader; `test/ui_copy_catalog_test.dart` | `test/app_translation_catalog_failure_test.dart`, "a changed placeholder contract is invalid_catalog" |
| No work without a source | `test/voice_works_rights_test.dart` (voice list; every guitar lesson with a work stands in the rights record) | same file, "the check finds"; for guitar only the record is compared |
| The label says only what the app can check | `test/content_truth_guard_test.dart`, "124 of 344 are practicable…" and the two tests after it | same file, "bites: a drifted port, a false "measured"…" |

## 3. Module gates

| Rule | Test | Broken example |
|---|---|---|
| A module opens on the checkpoint of the one before | `test/module_gate_checkpoint_test.dart` | "bites: a measured lesson appended after the checkpoint is caught" |
| Four exceptions, no fifth: `gtr-s1-m01-08`, `ear-s1-m04-08`, `ear-s2-m05-06`, `ear-s2-m07-05` | same file; `test/content_truth_guard_test.dart`, "the four module-gate exceptions" | "bites: a fifth, a missing one, a wrong reason" |
| The two branches of guitar level 4 do not lock each other | `test/content_truth_guard_test.dart`, "the two S4 tracks do not lock each other" (level tests); `test/v1_course_catalog_test.dart` (modules) | "bites: … cross lock" |
| Five matching exercises with their own answer table: `gtr-s1-m03-11`, `gtr-s2-m06-14`, `gtr-s1-m01-10`, `gtr-s1-m02-11`, `gtr-s2-m07-11` | `test/drill_text_match_test.dart` (the table is written by hand and compared with every question) | - |
| Two choices only in `gtr-s1-m01-10` and `gtr-s1-m02-11` | same file, two tests | - (every other table must have three or more) |
| Answers are not predictable from their order | same file, "shown values never repeat, answers repeat and vary" | - |

## 4. What this page does not say

- Bars and notes are counted only in lines the microphone judges. Lines that are only read (chord charts, exercises written as a sentence, runs of scale degrees) are not counted.
- The bar rule counts a line without a time signature as 4/4, as the app reads it (section 5). It knows whether a bar is full, not whether the music is good: nobody has listened to the lines.
- Piano and voice are closed in this version; only their reader rules (section 1) and the voice rights list are held here.
- No music teacher or other outside person looked at the lessons.

## 5. Bars that were not full (2026-12-24)

77 of the 109 guitar lines the microphone judges write no time signature. In 25 lessons a bar then had more or fewer than four beats, and the app filled the rest with silence that nobody had written. That silence is now written down. **Every attack stays on the beat where it was** and each line keeps its length (compared with the app's own parser for all 25), so what is judged does not change at the lessons' tempos (above 150 beats a minute a held note would be listened to for longer). Only where a held note is written does the example sound ring longer.

| Lessons | What is written now | Reason in the lesson's own text |
|---|---|---|
| `gtr-s1-m01-07`, `gtr-s2-m09-01` | bar lines only | no click, "take your time"; the notes already filled whole bars |
| `gtr-s1-m02-02`, `gtr-s1-m02-03` | four notes, then the fifth and a rest of three beats | "five-note line twice": the second time starts on the first beat of a bar |
| `gtr-s2-m09-04`, `m09-05`, `m09-11`, `gtr-s3-m11-01`, `gtr-s4-m17-02`, `m17-03`, `m17-08` | the last note as a quarter, then a rest | "in quarter notes" |
| `gtr-s3-m11-09` | a rest of one beat after each key | "use the free beat at the end of each key to move your hand" |
| `gtr-s2-m09-03`, `m09-10` | a rest of two beats after each pair | no click; pairs; in `m09-10` the difference is read "after each pair" |
| `gtr-s3-m11-06`, `m14-01`, `gtr-s4-m19a-01`, `m19a-09`, `m19b-01` | a rest after each group | no click; the groups are named in the task |
| `gtr-s2-m09-06`, `gtr-s4-m17-01` | a rest after the last note | no click; one run without groups |
| `gtr-s2-m09-12`, `gtr-s4-m17-09` | the last note of a short bar held to its end | "I let the long notes ring their full length" |
| `gtr-s3-m11-07` | the last note of each lick held to the end of the bar | "I let the last note of each lick ring" |
| `gtr-s4-m17-05` | the last 1 held for two beats | "hold each final 1 for two beats" |

**Trap:** in a guitar line `E5 hr` is a chord name before a rhythm, not the note E5. Write `E5:q hr`.
