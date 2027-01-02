# How well claps and taps are heard in a rhythm line

2027-01-02. Numbers: [numbers.md](numbers.md), written by `tools/clap_measure/`
(how to run: its README). Nothing here was tried on a phone, in a real room or
with a person playing. No sentence an app user reads is added or changed, and
nothing in the app is changed.

## What was measured

- The app's own path for a clapping run: `PracticeSessionController`, the
  capture buffer with its click filter, `judgeNote` for a rhythm event (the
  rule-based attack search; the note model is not used), the timing reference
  without latency calibration, and the pass rule of the level.
- Free recordings from the Freesound One-Shot Percussive Sounds set (CC0 and
  CC BY 3.0 only): 30 files named as claps, 11 knocks on wood or a table,
  71 hand drum hits. Picked by name and licence; nobody listened to them, so a
  set may hold a sound of another kind. The set gives them at 16 kHz with the
  peak normalised. The tables about what is heard use every file; the verdict
  and rest tables take the first 48 of the 71 drum files.
- Made-up claps, knocks and drum strokes with an exact start.
- Pink room noise and the app's metronome click, mixed at stated levels. All
  levels are at the microphone; how loud a phone records a real clap is not
  known from this.

## What passes (in this measurement)

- **A quiet room.** With hits at -12 dBFS peak and noise at -40 dBFS or lower,
  every hit of all three kinds was heard.
- **Timing.** At noise -30 dBFS or lower the app takes a hit 3 to 11 ms early,
  with 11 ms or less of scatter. That is small beside the tightest window
  (±50 ms).
- **On time and off time are told apart.** At noise -50 dBFS every on-time hit
  was counted on time and every hit off by the window plus 60 ms was counted
  off, at all four levels. (Runs with 6 of 8 on time pass only level 1, whose
  bar is 75 %; that is the rule, not a hearing fault.)
- **The click.** With hits at room noise -50 and -30 dBFS, a click that was
  absent or at -20, -6 or 0 dBFS gave the same results. With nobody clapping it
  changed nothing either, at noise -70 to -20. The made-up click is clean; a
  phone speaker may not be.
- **Tempo.** Quarter notes up to 100 BPM and eighth notes up to 100 BPM for
  knocks and drum strokes: all heard.

## What does not pass

- **Noise.** At -30 dBFS (18 dB under the hit peak) claps drop to 77 to 85 %
  heard. At -20 dBFS 48 to 88 % are heard and the scatter is
  over 100 ms: the app takes noise for the hit.
- **Noise with nobody clapping** is taken as a hit on 13 % of beats at
  -30 dBFS and 38 % at -20 dBFS.
- **Soft hits.** At -24 dBFS most are heard (81 to 100 %). At -36 dBFS in a
  very quiet room (-70) 0 to 67 % are heard, with noise at -50 no more than
  15 %. At -42 dBFS nothing is heard. At -30 dBFS and noise -50 dBFS some
  kinds fall to 10 %.
- **Recorded claps in fast eighths:** 96 % heard at 60 BPM, 94 % at 80,
  88 % at 100. A level asks for 80 % heard.
- **Extra hits are not noticed.** A run is judged only by the hit nearest each
  written one. Hits were made at an even pace without following the line, at all
  four levels. At one every 330 ms, 5 of 6 runs passed at every level with
  every kind: 330 ms is close to a third of the beat, so the app's own
  reference absorbs the shift. At one every 170 ms most runs passed level 1
  (recorded knocks none), some passed level 2, none passed level 3 or 4. One
  hit every 730 ms never passed.
- **Rests are not checked.** On a line with a rest after every note, a hit on
  every beat, the rests too, passed every run at all four levels.

## Limits a rhythm lesson must keep

For ORD-OSTINATO-079:

1. Ask for a quiet place and clear, firm claps or taps. Do not promise that a
   soft tap is heard.
2. Keep claps at eighth notes or slower, and eighths at 80 BPM or slower.
   Sixteenth notes and triplets were not measured: do not write them in a
   listened line without measuring them.
3. The level windows (±90, ±75, ±60, ±50 ms) can stay as far as the attack
   search goes. Real latency and its calibration decide this on a phone.
4. A passed run does not show that only the written beats were clapped. No
   lesson or text may say that rests or extra claps are checked.
5. A lesson that is about rests or leaving a beat out must not rest its pass on
   listening alone.

## The change the app would need (described, not made)

To notice extra hits, a rhythm run would have to look at all the audio between
the count-in and the end, not only at one window per written note: count the
attacks that belong to no note (further than the level's window from every
written time, after the run's own offset), and not pass a run with more than a
small share of them. Room noise and a ringing drum make attacks too, so the
share has to be set by measurement; this harness can do it (the even-pace rows
and the noise rows). It touches the session controller and the pass rule, and
the criteria version.

## What only a real phone shows (OS-68)

- How loud claps and taps arrive at the microphone, and what the phone's own
  gain control and noise reduction do to them.
- Echo of a real room, other people, speech and music (only steady noise was
  measured).
- The click through a real speaker, and timing with latency calibration, which
  was not measured here.
