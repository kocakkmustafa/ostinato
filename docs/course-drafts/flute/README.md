# Flute and recorder course: lesson drafts

**Drafts, NOT APPROVED.** Nothing here is used by the app.

150 lessons and 5 level tests, stages 0 to 4, Turkish and English. One course for the concert
flute and the soprano recorder: every note lies inside the range both can play.

| File | Holds |
|---|---|
| `course.json` | instruments, counts, programme shape, pass rule, the pass sentences |
| `stage0.json` ... `stage4.json` | the lessons of a stage, the level test last |
| `check.py` | checks counts, fields, range, bar lengths, note order, breathing, programme days |
| `FOUNDER-LIST.md` | the important sentences (written by `check.py --write`) |
| `READING.md` | the full reading of every lesson by a reader that did not write it |

## Shape of a lesson

- `id`, `type` (`test` for a level test), `day` (week and session of the stage's programme:
  four sessions a week, two lessons a session).
- `meter`, `tempo` [start, target] in quarter notes a minute, also in 6/8.
- `by`: `app` (measured: pitch and time of single notes) or `self` (not measured; the learner
  ticks `check`). Slurs, short notes, accents, tone and breathing are `self`.
- `new`: notes met for the first time. `play`: the written line.
- `tr`, `en`: `title`, `goal`, `text`, and `check` for `self`.

`play` tokens, separated by spaces: a note is scientific pitch with its length in quarter beats
(`F#4:0.5`; no length means one beat). `R` is a rest, `|` a bar line, `,` a breath. `(` before
a note and `)` after one mark a slur, `'` a short note, `^` an accent, `_` a tie into the next
note. Pitches are as written for the player; a soprano recorder sounds one octave higher.

## Pass rule

Taken from the app (`practice_outcome.dart`); `check.py` compares the numbers and every pass
sentence with it. A measured lesson shows `passText.app.<stage>`, a level test
`passText.test.<stage>`, every other lesson `passText.self`. A lesson counts at the start tempo
or faster, a level test only at the target tempo. The joining step must keep stage = level and
mark the level tests as checkpoints (`M!`), or change the sentences with the rule.

## Sources

The tunes and texts are original. No recording, score or text of another source was copied.
The fingering statements (which fingers are used for a new note) are general playing knowledge.
They were compared only with web search summaries on 2027-01-02; the pages themselves could not
be opened and none of the summaries states a licence:
`https://americanrecorder.org/recorder_fingering_charts.php`, `https://recorder-chart.com/`,
`https://www.fmmll.com/`, `https://fingerchart.com/flute-fingering-chart/`,
`https://www.wfg.woodwind.org/flute/fl_alt_3.html`. The summaries confirmed only part of them and
disagreed on the flute's top D. **They are not verified** and belong to the check with a real
instrument. Where a recorder fingering was not certain, the lesson says to use the instrument's
chart.

## Checks before release (need a real instrument)

1. Every fingering statement, on a flute and on a recorder (baroque and German system).
2. That the app hears every note from C4 to D6 on both instruments, the recorder sounding an
   octave higher (up to about 2350 Hz).
3. That breath noise and a soft first tone do not turn right notes into wrong ones.
4. That tempos and breath places are playable for a beginner on both instruments.
5. That flute players have a C foot or a B foot (low C).
