# Song drafts (not in the app)

Drafts of free and own pieces for eight courses: guitar, piano, voice, ukulele, electric bass, violin, flute and recorder, rhythm and hand percussion. Levels 1 to 4. A later step builds the song library from them. Nothing here is loaded by the app, and no title is approved (`sentences-not-approved.md`).

Check from the repository root: `python3 docs/song-drafts/check.py` and `python3 docs/song-drafts/check.py --self-test`.

## Files

- `pieces/<course>.json`: the pieces of one course.
- `sources.json`: every outside source with link, licence note and when it was read.
- `sentences-not-approved.md`: every sentence a person would read.
- `pre-release-checks.md`: what only a person with an instrument or a phone can judge.

## Notes format

This is only a plain format for the drafts. It is not the lesson format.

- Bars are separated by `|`, notes by spaces.
- A note is pitch and length: `C4:q`, `F#4:e`, `Bb3:h.`. Middle C is C4. `x:q` is a clap or a stroke without pitch.
- Lengths: `w` whole, `h` half, `q` quarter, `e` eighth, `s` sixteenth; `.` adds half; `~` ties two lengths.
- A rest is the length and `r`: `qr`, `hr`.
- `tempo` counts quarter notes per minute.
- `lowerLine` is a left hand line (own piano pieces).
- Pitches are sounding pitches. Flute and recorder pieces use the range D4 to A5 of the written part (a soprano recorder sounds one octave higher).

## Why a piece counts as free

- **Own pieces:** new notes written by an AI session for this project on 2027-01-02. No outside score or recording was used. They were compared with each other and with the other pieces here, not with all existing music. No claim of copyright is made here.
- **Public domain pieces:** the notes are rebuilt from a lesson of this app (`derivedFrom`), which was written from an old print named in `docs/legal/`. The check rebuilds them and fails when they differ. Every named person behind the notes died in 1926 or earlier (life plus 100 years, the longest term the project counts with); a tune without a known composer was in print by the stated year. No words, fingerings, harmony or recordings are taken.

## What was not verified

- The old prints were not opened again for these drafts: the host that holds most scans was not reachable from the writing session. The records in `docs/legal/` are relied on, with their dates; for piano scans they do not record the day of reading.
- Years of death were confirmed on 2027-01-02 only as web search summaries for Petzold, Türk, Czerny, Sor, Carulli, Beethoven and Brahms. The print years of the three French songs were not confirmed by such a search; they rest on the records in `docs/legal/`.
- No lawyer, teacher or musician has looked at these drafts. No instrument has played them.
