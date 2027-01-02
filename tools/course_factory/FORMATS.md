# Differences between the draft formats

Converted on 2027-01-02 from the draft branches of ORD-OSTINATO-088 to 093: 803 of 803 entries,
no lint fault.

| Course | Converted | Lessons | Tests | Entries per stage 0-4 | Drafts commit |
|---|---|---|---|---|---|
| ukulele | 150 | 145 | 5 | 30 / 30 / 30 / 30 / 30 | 1560a79c |
| bass | 155 | 150 | 5 | 31 / 31 / 31 / 31 / 31 | c6e1bd94 |
| violin | 160 | 156 | 4 (none in stage 0) | 14 / 39 / 35 / 36 / 36 | b46dc79e |
| flute | 155 | 150 | 5 | 15 / 35 / 35 / 35 / 35 | 6b92fa64 |
| rhythm | 101 | 96 | 5 | 9 / 23 / 25 / 25 / 19 | 4acd1a5d |
| reading-theory | 82 | 77 | 5 | 7 / 19 / 19 / 19 / 18 | 95ab8a9e |

## Per course

**Ukulele.** A bare list per stage file. `kind`, `text`, `tempo.start/target` (null for tuning),
`pass.type` (`tuner`, `notes`, `rhythm`, `chord`, `self`, `test`). Programme: week, **day**,
sessions per week; minutes per lesson. `play` is a list of blocks (`tuning`, `strum`, `pick`,
`melody`). `chord` is a self-check. Level tests have the id number 30, not `-test`.

**Bass.** The level test is a separate `test` object with `parts`, each with its own tempo and
rule; it has no `how` or `play`. Text is `how`; `module` names the group. `pass.by` is `sound` or
`self`. Programme: only the **day** of a 31-day stage: no week, session, sessions per week or
minutes. `play` is bars of fret tokens.

**Violin.** Text is `tip` (plus `hand`). `checks` are the self-check lines. Tempo is in
`pass.tempo.open/target`; self-check lessons only have `bpm`. Programme: week, session;
sessions per week and minutes per session (a text, `10-20`) on the stage file; no minutes per
lesson. Each lesson also names its practice **block** (warm-up, technique, piece, ear or reading,
review), kept as `programme.block`; only violin has it. Also `meter`, `beat`, `position`, `startPosition`, `shifts`, `stroke`, `skill`, and
`parts` of a test as bar ranges. Approval field is `status`. Stage 0 has no level test.

**Flute and recorder.** Sentences are grouped by language (`tr`, `en`), not by field. Pass
sentences and rule live in `course.json`, not in the lesson; the converter copies them in.
`course.json` also holds `founderList` (which lesson sentences go on the founder list).
`tempo` is a pair. No `stage` or approval per lesson. Programme is `day` = {week, session};
sessions per week and minutes per session in `course.json`. Also `new` (notes met first).

**Rhythm.** Text is `how`; `input` is `clap`, `tap` or `self`. Programme: week, session;
sessions per week on the stage file; minutes per lesson. `play` is a list of rhythm lines,
level tests carry a tempo per line and none for the lesson. Extras: `steps`, `silentBars`,
`ownAnswer`, `echo`, `twoHands`.

**Reading and theory.** Nothing is played: `questions` with answers, `pass` = {correct, of,
rule}. One `tempo` number that only paces what is shown. Programme: week, session, minutes per
lesson; sessions per week and minutes per session in `course.json`. `labels` and `noteNamesTr`
there are needed to show answers.

## Nothing is dropped silently

A field a reader does not know, in a lesson, a nested block or a draft file, is named and the exit
code is 1; so is a `*.json` file that no reader opens. Course-wide fields are kept whole in
`<course>/course.json`. The one field not copied is the bass `programme.name`, which only repeats
course and stage and is checked against them.

## For the loading step

- **Programme fields are not equal.** Sessions per week: missing for bass. Minutes per lesson:
  ukulele, rhythm, reading-theory only; minutes per session: violin, flute, reading-theory only;
  bass has neither. Missing values are `null`, none is guessed.
- **Not in any draft,** though `content/v1/` needs them: `referenceAudio`, `safety`,
  `practice.engineSteps`, `practice.measurement`, `fallback`, `prerequisites`, `commonErrors`,
  `adaptation`, `expertPending`.
- **Six notations** are kept as written; none is yet the app's written line. The rhythm drafts
  use 5/8, 7/8 and 9/8, which the app does not read (see their README).
- **Ids** are `uke-`, `bass-`, `vln-`, `flt-`, `rhy-`, `rt-`; `content/v1/` uses
  `<course>-sN-mNN-NN`.
- Only `en` and `tr` exist.
