# Violin course drafts (stages 0 to 4)

Status: drafts. Every sentence is NOT APPROVED. `FOUNDER-LIST.md` holds the important ones,
`READING.md` the lesson by lesson reading (each reading names the commit it read).
Nothing here is loaded by the app.

160 entries: 156 lessons and 4 level tests (stages 1 to 4), open strings to third position.

## Files
- `src/stageN.py`: the authored rows. Edit these.
- `build.py`: writes `stage-N.json`, `FOUNDER-LIST.md`.
- `check.py`: counts, complete fields, bar lengths, notes inside the reach of the hand, shifts, pass sentences against the app's code, outputs up to date.

## Fields of one entry (`stage-N.json`, key `lessons`)
`id`, `kind` (lesson or test), `stage`, `order`, `skill`, `programme` (week, session, block),
`title`, `goal`, `tip` (each `en` and `tr`), `play`, `meter`, `bpm`, `position` (1, 3 or "1+3"),
`beat` (what `bpm` counts: `q`, or `q.` in 6/8),
`hand` (sentence on the hand, where needed), `startPosition` and `shifts` (`bar`, `note` counted
from 1 with rests, new `position`, arriving `finger`, null while an open string sounds),
`checks` (the own-check lines of a `self` entry), `parts` (of a level test: `bars` first and
last, `title`; each part is passed by itself),
`stroke` (bow or pizzicato), `pass`, `status`.

## `play`
Bars separated by `|`, tokens by spaces. A note is name, octave and value (`F#4:e`); `r` is a rest.
Values: `w h. h q. q e. e s`; no value means `q`. `~` after a note joins it to the next one
(slur, or tie when the pitch is the same). `^` after a note means a short, separate stroke.
`r:w` alone marks a lesson without a played line.

## `pass`
`by` is `self` (the learner's own check, not measured), `notes` or `test`; `text` is the sentence a
person reads. The numbers follow the app's rule for a line of single notes
(`lib/app/practice/loop/practice_outcome.dart`, read by `check.py`): 80, 85, 85 and 90 of 100 for
stages 1 to 4 (stage 0 as stage 1), over the notes that can be judged, with at least 80 of 100 heard.
`tempo.open` or faster opens the next lesson, `tempo.target` completes it. A level test is passed at
the target tempo only and counts an unheard note as missed. `open` is target minus 10, at least 40:
a proposal. `centsProposal` is a proposal as well; the app has no cent rule for the violin.

## Programme
Four sessions a week, two entries per session, in the written order.

## Sources
All lines and texts were written for these drafts. No outside melody, text or recording was used.

## Before release (needs a real violin)
- Play every line at its tempo; confirm fingering, shifts and that the tempo is playable.
- Confirm what the app really hears (pitch in cents, slurred notes, low G, high D6) and set the limits.
- Check the posture, bow and vibrato advice with the instrument in hand.
