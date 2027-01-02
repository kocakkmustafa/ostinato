# What can be measured for ukulele, electric bass, flute and recorder

2027-01-02. Numbers: [numbers.md](numbers.md), written by
`tools/course_measure/` (how to run: its README). Nothing here was tried on a
phone or with a person playing. No sentence an app user reads is added or
changed, so there is no sentence list to approve.

## What was measured

- The lessons' own judge (`judgeNote`), unchanged, and beside it the same
  beginning finder with the pitch check opened to the instrument's range.
- Made-up notes over each instrument's range, on two paths: `clean` and
  `phone` (low cut and pink noise, made up too).
- Free recordings: TinySOL flute and bowed double bass (CC BY 4.0).
- Each right note is asked as itself, then as a semitone and an octave above.
- Lines of notes placed up to 60 ms early or late on purpose.

## Per instrument

### Ukulele (made-up sound only)

- Notes: 22 of 22 accepted, no wrong note accepted, both paths.
- Beginnings 24 of 24; a few extra ones on the phone path; rhythm error about
  11 to 13 ms (the finder is a little early).
- Not measured: any recording. No usable set was found and opened.
- Only a real instrument shows: the high g string, strums and chords, a quiet
  body, the phone's distance.

### Electric bass

- The lessons' pitch check starts at 60 Hz. The 7 lowest notes (E1 to A#1) are
  always "could not hear"; with the range opened, made-up notes are 28 of 28.
  **A bass course needs the range widened in the engine or the app.**
- Bowed double bass, as a stand-in for low pitch only: 74 % accepted as the
  judge is (clean), 79 % opened; 66 % and 71 % on the phone path. A wrong note
  is accepted in 2 to 3 % of asks.
- Beginnings 88 % (clean) and 71 % (phone) on lines built from those notes.
- Not measured: a plucked electric bass recording. The one set found forbids
  commercial use.
- Only a real instrument shows: whether the phone hears the lowest strings at
  all, muting, ringing strings.

### Flute

- Pitch is not the gap: told where a recorded note begins, the check accepts
  95 % (98 % opened) of real flute notes.
- **The beginning finder is the gap.** On recorded flute it finds no beginning
  for about 9 of 10 single notes, so the judge says "could not hear"
  (8 % accepted clean, 13 % phone). In lines it finds 17 to 38 % of the
  beginnings, about 30 ms late.
- Made-up flute says the same more mildly: 38 to 57 % accepted.
- The finder's newer part was trained on guitar notes only.
- **A flute course cannot use the lesson judge as it is.** It needs a beginning
  finder for wind notes, or a task type that judges held pitch without one.
- Not measured: slurred and tongued playing on recordings (made-up slurs only),
  breath noise. Only a real flute and player show these.

### Soprano recorder (made-up sound only)

- Same pattern as flute: pitch 96 to 100 % when told the beginning, 52 to 63 %
  through the judge; about half the beginnings in lines.
- The pitch check ends at 1400 Hz; the opened range covers the top notes.
- Not measured: any recording; none with note labels was found.

## For the course factory (ORD-OSTINATO-067)

1. Run this tool on each change of the range, the beginning finder or a new
   instrument (one entry in `Instrument`).
2. Bass: widen the pitch range before lessons are written for E1 to A#1.
3. Flute and recorder: settle the beginning finder before note lessons are
   marked as measured. Until then say "shown, not measured".
4. Ukulele: single notes look measurable; say it rests on made-up sound.

## Before release (needs an instrument and a person)

- Ukulele, electric bass, flute and recorder: one lesson of each played into a
  phone, notes and rhythm compared with what was played.

## Data and licences

The full record, one entry per set with link, licence, date read and use:
[datasets.json](../../../tools/course_measure/datasets.json). Used: TinySOL
only (Cella, Ghisi, Lostanlen, Levy, Fineberg and Maresz; CC BY 4.0;
https://zenodo.org/records/3685367). No audio is committed.

## Limits of these numbers

- Made-up sound is kinder than a room; its numbers are a ceiling, not a result.
- TinySOL has no hand-marked beginnings; the start is taken from the level, so
  the timing figures on recordings are approximate.
- The click filter the app puts on the microphone is not applied here.
- The checks of the repository do not run this folder's tests.
