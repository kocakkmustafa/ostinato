# Reading and theory course: lesson drafts

Drafts for ORD-OSTINATO-080, stages 0 to 4: 77 lessons and 5 level tests. Nothing here is in the
app. Every sentence is **NOT APPROVED**; the important ones are in `FOUNDER-LIST.md`.

- `course.json`: stages, programme, labels of coded answers, Turkish note names.
- `stage-0.json` to `stage-4.json`: for each lesson the goal, the text, what is played (`play`),
  the tempo, the questions with answers, the pass rule and the programme day.
- `lessons.py` and `build.py` are the source. Edit, run `python3 build.py`, then `python3 check.py`.

Note tokens and lengths are described at the top of `build.py`.

For the joining step:

- A note answer is a letter (`F#`); show it with the language's own note names.
- A coded answer (`M3`, `dim`, `2#`) takes its words from `labels` in `course.json`; `2#` means two
  sharps, `1b` one flat, `0` none. Beat values use a dot as the decimal mark.
- The order of choices is mixed but stable; the check refuses answers or answer places that are all
  the same or follow a visible pattern. Shuffling on screen is still welcome.
- A question draws what its `verify` block names (the pitch, pitches or note length).
- `play.keys` is the key signature of each bar; pitches stay spelled as they sound. `play.marks`
  lists the written signs by bar (dynamics, endings, chord symbols, section letters).
- The pass rule is the app's rule for screen questions (80 % at levels 1 and 2, 85 % at 3 and 4,
  rounded up; stage 0 counts as level 1). `tempo` only sets the pace of what is shown; no start
  tempo has to be reached, because nothing is played into the microphone.
- Transposing instruments are left out.
- The course needs no instrument and no microphone. Nothing in it is measured by ear.
