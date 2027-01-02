# Ukulele course drafts

Drafts for a later step to turn into the course lesson format. Nothing here is packaged with the app.
Every sentence is **NOT APPROVED**; the important ones are listed in `FOUNDER-LIST.md`. `READING.md` is the
record of the independent reading.

## Files

| File | Holds |
|---|---|
| `stage0.py` ... `stage4.py` | the written source, one row per lesson |
| `stage-0.json` ... `stage-4.json` | what a script reads: 30 entries per stage, 29 lessons and 1 level test |
| `build.py` | writes the JSON and the sentence list from the source |
| `check.py` | counts, fields, instrument range, bar lengths, chord spelling, JSON matches source |

After a change: `python3 build.py && python3 check.py`.

## One entry

`id`, `kind` (`lesson` or `test`), `stage` 0-4, `programme` (`week` 1-6, `day` 1-5, `sessionsPerWeek`),
`title`, `goal`, `text` (`tr`, `en`), `play`, `tempo` (`start`, `target` in quarter notes per minute;
`null` only for tuning), `pass` (`type` and sentence), `minutes`, `approval`.

`play` is a list of blocks:

- `tuning`: the target note of each string.
- `strum`: one chord per bar in `bars`, `shapes` (frets of strings 4,3,2,1), `pattern` per eighth
  (`D` down, `U` up, `X` muting strike, `-` no strike).
- `pick`: as above; `strings` holds one token per eighth (`41` plucks strings 4 and 1 together).
  `checkedBy` is `learner` for a part of a level test the app cannot judge. The app judges one note at a
  time, so a line with two strings at once never gets the `notes` rule.
- `melody`: `bars` of `note` (scientific pitch), `duration` (`w h q e t`, `.` dotted, `t` triplet eighth),
  `string`, `fret`; or `rest`.

`pass.type`: `tuner`, `notes`, `rhythm`, `chord` (self-check), `self`, `test`.

The numbers in the pass sentences are the app's own (note accuracy and on-time share by level, at least
80% heard, tuner within 5 cents); `check.py` reads them from `lib/app/`. Taken for the next step to confirm:
stage 0 and 1 are level 1, stages 2, 3 and 4 are levels 2, 3 and 4. A `rhythm` entry is meant to be measured
as a rhythm-only line (on-time window 90, 75, 60, 50 ms by level), a `test` at the target tempo.

## Instrument

Right-handed, four strings, high-G tuning G4 C4 E4 A4, frets 0-12 (C4 to A5). Low-G and baritone are not covered.

## Sources

Only `docs/UKULELE-BEGINNER-WRITTEN.md` of this repository (tuning, string and finger conventions, first chords;
its outside links were not opened again for these drafts). All exercises and tunes are written for these drafts;
no song, recording or other outside material is used.

## Before release, on a real instrument

Nothing below was tried: no sound was played.

- Tuner: the high G string is shown as G4, not an octave lower.
- Note checks: are the 80-90% limits reachable on a ukulele with a phone microphone.
- Strummed chords are left to self-check; muted strums (`X`) may not be heard as strokes.
- Hands: barre chords, slides, campanella, fan stroke, frets 10-12 on a soprano body.
- Lesson minutes and start and target tempos are estimates.
