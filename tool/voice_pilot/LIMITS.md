# O2-157 voice pilot: limits, written before the first run

Written 2026-12-24 by Claude Opus 5.6 (acc4, package 6), before `run_pilot.sh` was started. A limit is not changed after a number was seen; a failed class is closed or repaired, not re-defined.

Known before: experiment E54 (2026-11-01) measured another path (the YIN reader alone, 93 ms windows at the full rate, room and noise simulated) on 727 notes of the same recordings: middle error about 3 cents, 95 of 100 within 26 to 32 cents. So a failure of limit 1 is likely. This run measures the path of the app: `VoiceTracker`, then the note window of `judgeVoice`.

**Material:** vocadito 1.0, 40 solo recordings by 29 singers in several languages, pitch curve and notes annotated by people. Bittner, Pasalo, Bosch, Meseguer-Brocal, Rubinstein, 2021, Zenodo 5578807, CC BY 4.0. The pitch curve is the independent reference; the app's pitch reader had no part in it. Recordings made by the singers themselves, not in our app and not on a named phone.

**A note counts** when its reference is voiced in at least 80 of 100 places of the window the app judges. All others are listed as "no reference", never dropped silently.

**Classes:** height low (under E3), middle (E3 to D#4), high (from E4); length short (0.25 to 0.5 s), long (0.5 s and more). Notes under 0.25 s are outside: no voice lesson asks for them to be judged. A class needs 50 notes of 5 singers; below that it is "not shown".

| # | Limit, for each class and each condition | Source |
|---|---|---|
| 1 | absolute pitch error, octaves folded: 95 of 100 notes within 15 cents | roadmap O2-157 and section 10 |
| 2 | at least 80 of 100 notes are heard | roadmap section 10 |
| 3 | silence, noise and hum alone: 0 notes judged | roadmap section 10, "no confidence, 0 points" |
| 4 | an accepted distance T (25, 30, 35, 40, 50 cents) stays in the app only where a note sung exactly on pitch is called "different" in at most 2 of 100 cases | ours |

**Conditions:** `clean`; `phone` = low cut at 120 Hz, automatic gain, pink noise 25 dB under the voice, 16 bit. The second is a simulation and no phone result.

**What a pass would allow us to say:** on these recordings the reader is within the measured distance. **Never:** that a phone was tested, that a singer or teacher took part in our test, or that the voice course is accurate for everyone. Speech alone is not in the material, so "talking gives 0 points" stays not shown.
