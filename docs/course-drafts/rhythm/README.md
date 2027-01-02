# Rhythm and hand percussion course: drafts

**NOT APPROVED.** Every sentence in these files that a person would read is a draft. Musical content for row OS-46, written 2027-01-02. It is not the app's lesson
format; the order that builds the course turns it into that format, adds the other languages and
measures it. No drum kit. All patterns and texts were written for these drafts; no outside source
and no licensed material is used.

## Files

| File | Content |
|---|---|
| `stage-0.json` to `stage-4.json` | 96 lessons and 5 level tests; each stage has its programme and daily routine |
| `FOUNDER-LIST.md` | the important sentences (what is heard, measured, promised; screen texts) |
| `READING.md` | the reading of every lesson by a reader that did not write it |
| `check.py` | counts, fields, bar lengths, tempo, strokes, programme days (`python3 check.py`) |

Stages 0 and 1 are meant to be free. Lessons are in teaching order.

## Fields

- `play[].rhythm`: the app's written line (`meter: bars`), tokens `w h q e s t`, `ee`, `.` dotted,
  `~` tie, `r` rest.
- `input`: `clap` (microphone), `tap` (screen), `self` (not measured).
- `play[].sounds` (`low`/`high`) and `play[].hands` (`R`/`L`): one mark per clap, shown only.
- `play[].accents`: which claps are stronger (counted from 0), shown only.
- `silentBars` (the click is silent), `steps` (tempo ladder), `echo` (hear, then repeat),
  `ownAnswer` (the learner invents the next bars), `twoHands` (eighth counts of each hand).
- `pass`: the app's rhythm rule for the level (on-time window, on-time share, heard share), read by
  `check.py` from `lib/app/practice/loop/`. Stage 0 uses level 1. Tests are tried at their own speed.
- `programme`: week and session inside the stage; `minutes` is the lesson's share of a session.

## Open for the build

- The app reads no 5/8, 7/8 or 9/8 line yet (a bar must hold whole quarter notes). `check.py` lists
  the lessons that need it. The build adds these meters; the lessons are not to be rewritten around
  them without saying so.
- Every tempo counts quarter notes, also in 6/8 and 12/8, like the app's written lines. How the click
  groups an uneven bar is to be built (2+3, 3+2, 2+2+3, 3+2+2, 2+2+2+3 as the lesson text says).

## Pre-release checks (real phone)

- Claps heard at sixteenths and triplets at the target speeds, with the click playing.
- Screen taps and table taps at the same speeds.
- Whether the low and high hand sounds are easy to make on a hand drum and on a table.
- The app's pass values against a beginner's real takes.
- Screen taps are judged by the microphone rule above; whether lessons take screen taps is to be built.
