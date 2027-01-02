# Adding one of the six new courses

Codes: `uke` ukulele, `bas` electric bass, `vln` violin, `flt` flute and recorder, `rhy`
rhythm and hand percussion, `rth` music reading and theory (`lib/app/course/new_courses.dart`).
All six are registered and closed. A course order writes only:

- `content/v1/<code>/<id>.json`, one lesson each
- `content/v1/<code>/review/READING.md`, `FOUNDER-LIST.md` and `PARTS.md`
- `assets/l10n/<tag>.<code>.json` for the 12 languages beside English and Turkish
- tests of its own, if it needs any

In `content/v1/<code>/` only the lessons are `.json` files: tools and tests read every
`.json` there as a lesson.

It does not touch `pubspec.yaml`, the message id table, `en.json` / `tr.json` or a switch.

## Lesson shape

The shape of the four first courses (`docs/v1-curriculum/00-ders-format-sozlesmesi.md`), with:

- id `<code>-sN-mMM-LL` or `<code>-sN-test`, N = 1 to 4. The entry stage 0 is module `m00` of
  level 1. Draft ids that start with `bass-` or `rt-` take the code above.
- `practice.programme`: `stage` (0 to 4), `week`, `session`, `sessionsPerWeek`, and when known
  `sessionMinutes` `[shortest, longest]` and `block`. The length of a lesson is `minutes`.
- `explanation` may have 1 to 6 points, `commonErrors` may be empty. `adaptation` is needed.
- A line in `sequence` is measured for `uke`, `bas`, `vln`, `flt` (single notes) and as rhythm
  for `rhy`, `rth`. Use measurement `M` only where it was measured
  (`docs/research/course-measure/REPORT.md`); otherwise `Ö`.
- A test section's `source` has the same form as in the first courses (`Görev metni…`).

## Level tests and their score

One shape: `<code>-sN-test`, measurement `M!`, passed part by part (`practice.sections`:
`drill`, `clap`, `keys`, `selfCheck`). Its score is what those parts rest on (measured,
answered on screen, own report); nothing else is stored. Levels 1 to 4 each have one; stage 0
has none.

## When a lesson counts as done

`test/new_courses_test.dart` holds every folder that exists to `test/support/course_checks.dart`:
every file reads, every stage has lessons, levels 1 to 4 have their test, every lesson is named
in `READING.md` with the hash of the text that was read, the founder list is marked
`NOT APPROVED`, the parts of every lesson stand in `PARTS.md` in their order, and all
languages are there. A course is merged only when all of it holds.

    python3 tool/course_catalog.py <code> --from DIR   # DIR/<tag>.json: {"English": "…"}
    python3 tool/course_catalog.py <code> --stamps     # lines for review/READING.md
    python3 tool/course_catalog.py <code> --count
    python3 tool/course_catalog.py <code> --parts      # after the parts are final
    flutter test test/new_courses_test.dart
    (cd rust && cargo test)                            # wording, tempo, range checks

Measuring on free recordings: `tools/course_measure/` (licence record in `datasets.json`).

## Not ready yet

- Music reading drafts ask written questions with fixed answers; no drill does that yet.
- Rhythm drafts use 5/8, 7/8 and 9/8, which the app does not read.
- Blown notes need `JudgeConfig(sustainedTone: true)` set for `flt`.

## Opening (later, not a course order)

As in `docs/openings/README.md`: `pubspec.yaml` assets, `packagedContentDirectories`,
`shippedCourseCatalogs`, the switch, the home card with its name and texts.

## Size

Ten courses do not fit today's package ceilings (`tools/size_baseline.v1.json`). Estimate from
the built asset bundle, compressed: language files about 7 kB a lesson, 6.5 MB today; with
about 800 more lessons about 12 MB, against a ceiling of 6.8 MB (`android.l10n_total`). The
whole Android package would pass its ceiling by a few MB as well. No ceiling was raised.
