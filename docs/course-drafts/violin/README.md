# Violin course drafts (stages 0 to 4)

Status: drafts. Every sentence is NOT APPROVED; all of them are listed in `sentences-NOT-APPROVED.md`.
Nothing here is loaded by the app.

160 entries: 156 lessons and 4 level tests (stages 1 to 4), open strings to third position.

## Files
- `src/stageN.py`: the authored rows. Edit these.
- `build.py`: writes `stage-N.json`, `pass-texts.json` and the sentence list.
- `check.py`: counts, complete fields, bar lengths, notes inside the reach of the position, outputs up to date.

## Fields of one entry (`stage-N.json`, key `lessons`)
`id`, `kind` (lesson or test), `stage`, `order`, `skill`, `programme` (week, session, block),
`title`, `goal`, `tip` (each `en` and `tr`), `play`, `meter`, `bpm`, `position` (1, 3 or "1+3"),
`stroke` (bow or pizzicato), `pass` (`by`, `share`, `cents`), `status`.

## `play`
Bars separated by `|`, tokens by spaces. A note is name, octave and value (`F#4:e`); `r` is a rest.
Values: `w h. h q. q e. e s`; no value means `q`. `~` after a note joins it to the next one
(slur, or tie when the pitch is the same). `^` after a note means a short, separate stroke.
`r:w` alone marks a lesson without a played line.

## `pass`
`self` is the learner's own check and is not measured. The shares and the cent limits
(40, 35, 30, 25, 20 for stages 0 to 4) are proposals; nothing was measured.

## Programme
Four sessions a week, two entries per session, in the written order.

## Sources
All lines and texts were written for these drafts. No outside melody, text or recording was used.

## Before release (needs a real violin)
- Play every line at its tempo; confirm fingering, shifts and that the tempo is playable.
- Confirm what the app really hears (pitch in cents, slurred notes, low G, high D6) and set the limits.
- Check the posture, bow and vibrato advice with the instrument in hand.
