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
| Every part of a test with sections can run (`ear-s1-test`, `ear-s2-test`, `ear-s2-m08-06`); the five guitar tests have no sections and are held | `test/content_truth_guard_test.dart`, "parts: runnable, supported…" | same file, "bites: stuck test, unsupported drill…" |
| A test can be taken from the start and gone on with where parts are missing | `test/test_flow_test.dart`; going on is shown on `ear-s2-m08-06` only, not on every test | - |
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
- The bar rule covers only lines that write their time signature. 77 of the 109 guitar lines the microphone judges write none (73 of them have bar lines); the app reads those as 4/4 and nothing holds their bars. Counted as 4/4, 25 lessons have a bar that is longer or shorter: `gtr-s1-m02-02` has five beats in a bar, so it is played with a hole of three. Whether the pause between two groups is meant has to be decided lesson by lesson; that is open.
- Piano and voice are closed in this version; only their reader rules (section 1) and the voice rights list are held here.
- No music teacher or other outside person looked at the lessons.
