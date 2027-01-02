# Electric bass course drafts (ORD-OSTINATO-089)

NOT APPROVED. Musical content only: 150 lessons and 5 level tests, stages 0 to 4, Turkish and English.
Not in the app package; no lesson format is decided here (ORD-OSTINATO-078 converts these drafts).

- `stage-0.json` ... `stage-4.json`: what a script reads. Written by `build.py` from `source/`.
- `FOUNDER-LIST.md`: the sentences the founder reads. `READING.md`: the record of the full reading by a reader that did not write the drafts.
- `python3 build.py` rewrites the files, `python3 check.py` checks counts, fields, bar lengths, frets, chord roots and drift.

## Reading a lesson

- `play.bars`: one list per bar. A token is `[h|p|s]` + string `E A D G` + fret (`x` = muted click) or `r` (rest),
  then length `w h q e s`, `.` dotted, `~` tied to the next note. `h` hammer-on, `p` pull-off, `s` slide from the note before.
- Standard four strings, sounding E1 A1 D2 G2, frets 0 to 12. `feel: shuffle` plays eighth pairs long-short.
- `play.chords`: one per bar when the bar follows a chord; its first note is then the root. `G+C` names one chord for each half of the bar.
- `tempo`: practice start and pass tempo in quarter notes per minute.
- `pass.by`: `sound` = single notes the app may be able to hear; `self` = the learner judges (muting, tone, own line).
- A `sound` pass states the app's rule (`PassCriteria`): 80, 85, 85, 90 % right by level, 80 % heard, stage 0 as level 1.
  The opening tempo opens the next lesson, except after a module's last lesson (a transition exercise) and in a test.
  `check.py` reads the shares from the app's code.
- `programme.day`: day inside a stage programme of 31 days; day 31 is the level test.

## Pre-release checks (need a real instrument)

- Whether a phone microphone hears the low notes (E1 to A1) well enough for any `sound` lesson.
- Tempo, comfort of the stretches and of the shifts, and how muting and ghost notes sound.

## Sources

Starting point: `../../BASS-BEGINNER-WRITTEN.md`, which lists its outside sources. No new outside source, song or recording was used.
Everything here is written from general music knowledge; no teacher or player has checked it.
