# Rhythm and hand percussion drafts: record of the full reading

Reader: one who wrote none of the drafts. 2027-01-02: every lesson and test read at commit 95d2201 for sense, spelling (TR, EN),
music (bar lengths, marks, accents, groupings) and promises. Pass sentences compared with the app code. Nothing was played or clapped;
no teacher or player checked anything.

**Open fault (1):** the pass sentence of the five level tests does not say what the app does. It says at least N% of ALL claps (or taps) must be on
time. The app counts over all notes only for piano test parts (`test_flow_screen.dart`, `testTry`); every other test part is judged like a
lesson: N% of the claps the app HEARS on time and at least 80% heard. As written, a run can pass with fewer than N% of all claps on time.

Seen, not counted as faults (for the build order and the pre-release):
- "on time (within N ms)": without latency calibration the app measures against the run's own steady offset.
- Screen taps: the app has no screen-tap judging yet (README says so); the "taps the app hears" sentences hold only once it is built.
- Lessons that ask to speak while clapping (rhy-s0-03, rhy-s1-05, rhy-s2-24): try on a real phone whether the voice is taken for a clap.

## Stage 0

- rhy-s0-01 Clap with the click: ok
- rhy-s0-02 Tap with one finger: ok
- rhy-s0-03 Count to four: ok
- rhy-s0-04 Stop and wait: ok
- rhy-s0-05 Slow, then quicker: ok
- rhy-s0-06 The strong first beat: ok
- rhy-s0-07 When the click is quiet: ok
- rhy-s0-08 Two hands in turn: ok
- rhy-s0-test Level test: the beat: FAULT: pass sentence (see above); the rest ok

## Stage 1

- rhy-s1-01 Quarter notes: ok
- rhy-s1-02 Half notes: ok
- rhy-s1-03 The whole note: ok
- rhy-s1-04 Long and short: ok
- rhy-s1-05 The quarter rest: ok
- rhy-s1-06 Longer rests: ok
- rhy-s1-07 A four-bar line with rests: ok
- rhy-s1-08 Two eighths in a beat: ok
- rhy-s1-09 Eighths and quarters: ok
- rhy-s1-10 Eighths on different beats: ok
- rhy-s1-11 Eighths and rests: ok
- rhy-s1-12 Three beats in a bar: ok
- rhy-s1-13 Three-four with eighths: ok
- rhy-s1-14 Two beats in a bar: ok
- rhy-s1-15 Clap on two and four: ok
- rhy-s1-16 A low and a high sound: ok
- rhy-s1-17 Low, high, high: ok
- rhy-s1-18 Right and left in eighths: ok
- rhy-s1-19 Listen and clap back: ok
- rhy-s1-20 Read before you clap: ok
- rhy-s1-21 Two lines, one piece: ok
- rhy-s1-22 Very slow and steady: ok
- rhy-s1-test Level test: basics: FAULT: pass sentence (see above); the rest ok

## Stage 2

- rhy-s2-01 The tie: ok
- rhy-s2-02 A tie across the bar line: ok
- rhy-s2-03 The dotted half: ok
- rhy-s2-04 Dotted quarter and eighth: ok
- rhy-s2-05 Reading dotted notes: ok
- rhy-s2-06 The eighth rest: ok
- rhy-s2-07 Only the off-beats: ok
- rhy-s2-08 On and off the beat: ok
- rhy-s2-09 Your first syncopation: ok
- rhy-s2-10 Syncopation in a line: ok
- rhy-s2-11 Six-eight: two big beats: ok
- rhy-s2-12 Long and short in six-eight: ok
- rhy-s2-13 Six-eight a bit faster: ok
- rhy-s2-14 Hand pattern: walking: ok
- rhy-s2-15 Hand pattern: answer on two: ok
- rhy-s2-16 Hand pattern: waltz: ok
- rhy-s2-17 Hand pattern: six-eight: ok
- rhy-s2-18 Piece: Morning walk: ok
- rhy-s2-19 Piece: Question and answer: ok
- rhy-s2-20 Piece: Light rain: ok
- rhy-s2-21 Loud and soft: ok
- rhy-s2-22 Eight new bars: ok
- rhy-s2-23 Quicker eighths: ok
- rhy-s2-24 Two quiet bars: ok
- rhy-s2-test Level test: first pieces: FAULT: pass sentence (see above); the rest ok

## Stage 3

- rhy-s3-01 Four sixteenths: ok
- rhy-s3-02 Sixteenths and eighths: ok
- rhy-s3-03 One long, two short: ok
- rhy-s3-04 Two short, one long: ok
- rhy-s3-05 Short, long, short: ok
- rhy-s3-06 Reading sixteenths: ok
- rhy-s3-07 Sixteenth rests: ok
- rhy-s3-08 Dotted eighth and sixteenth: ok
- rhy-s3-09 Triplets: ok
- rhy-s3-10 Three or two in a beat: ok
- rhy-s3-11 Swing feel: ok
- rhy-s3-12 Shuffle on the hand drum: ok
- rhy-s3-13 Hands: one pattern that swaps: ok
- rhy-s3-14 Hands: two and two: ok
- rhy-s3-15 A moving accent: ok
- rhy-s3-16 Ties across beats: ok
- rhy-s3-17 Sixteenth syncopation: ok
- rhy-s3-18 Twelve-eight: ok
- rhy-s3-19 Five beats: three and two: ok
- rhy-s3-20 Five beats: two and three: ok
- rhy-s3-21 Seven beats: ok
- rhy-s3-22 Three against four: ok
- rhy-s3-23 Reading piece: Stairs: ok
- rhy-s3-24 Reading piece: Corners: ok
- rhy-s3-test Level test: technique and reading: FAULT: pass sentence (see above); the rest ok

## Stage 4

- rhy-s4-01 Five-eight: two and three: ok
- rhy-s4-02 Five-eight: three and two: ok
- rhy-s4-03 Seven-eight: two, two, three: ok
- rhy-s4-04 Seven-eight: three, two, two: ok
- rhy-s4-05 Nine-eight aksak: ok
- rhy-s4-06 Aksak on the hand drum: ok
- rhy-s4-07 Three against two: ok
- rhy-s4-08 Three then two: ok
- rhy-s4-09 Long syncopated line: ok
- rhy-s4-10 Triplets meet sixteenths: ok
- rhy-s4-11 Break and return: ok
- rhy-s4-12 Speed ladder: ok
- rhy-s4-13 Half time, double time: ok
- rhy-s4-14 Concert piece: Lantern: ok
- rhy-s4-15 Concert piece: Seven steps: ok
- rhy-s4-16 Call and answer: ok
- rhy-s4-17 Your own ending: ok
- rhy-s4-18 Rehearsing a performance: ok
- rhy-s4-test Level test: performing: FAULT: pass sentence (see above); the rest ok
