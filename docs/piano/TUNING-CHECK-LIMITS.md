# Piano tuning check: limits (O2-164)

Written and committed before the first measurement. No line below moves after
a measurement; a class that misses its limit stays closed and is named in
`TUNING-CHECK-RESULTS.md`.

## What the check does

Lesson `pno-s1-m01-06` asks for A4, C4 and C3, one at a time and held. The
existing tuner engine (`PreciseTuner`) reads each key. From the three readings
the app keeps one number: how far the whole piano is from A4 = 440 Hz, in cents
(100 cents = one semitone).

## Rules of the check (what it may show and keep)

| Rule | Limit |
|---|---|
| Keys that must be read | all 3; no offset from fewer |
| A reading counts | the engine calls it confident: attack inside the buffer, readings within 3 cents, not from the late readings only |
| A key is accepted | 2 confident readings in a row of the asked key, within 3 cents of each other; their mean is kept |
| Asked key | nearest note is the asked one; any other note is "a different note", never a tuning value |
| Agreement of the 3 keys | highest minus lowest at most 20 cents; otherwise nothing is kept |
| Kept offset | the median of the 3 keys, at most 40 cents up or down; beyond that nothing is kept |
| Everything else | "Couldn't hear"; no number |

40 cents, because at 50 the nearest key is no longer certain.

## What the offset may change in later lessons

It moves the centre of the pitch window of a microphone run. The width stays
as it is (50 cents to each side), so a run is never judged more mildly: a key a
semitone away is refused with every offset the check can keep. Without a kept
offset the centre is standard pitch, as before. A MIDI keyboard ignores it.

## Limits of the measurement

A "case" is one held key at one offset. Errors are against the exact pitch the
sound was made with.

| Class | Shown at least | Shown values within 5 cents | No shown value beyond |
|---|---|---|---|
| A. made-up piano, clean | 95 % | 100 % | 5 cents |
| B. made-up piano through the phone channel, quiet and ordinary room | 80 % | 99 % | 10 cents |
| C. whole check (3 keys) on the sounds of B: kept offset | 80 % | 100 % | 5 cents |
| D. wrong key (a semitone, an octave, a fifth away) taken for the asked key | - | - | 0 cases |
| E. no key at all (silence, room noise, hum): a number shown | - | - | 0 cases |
| F. recorded real piano (University of Iowa set, fixtures AF-R002 to R004) | 3 of 3 | each inside the tolerance of its fixture | - |

Made-up sounds show that the arithmetic holds. They do not show how the check
does on a real piano in a real room; only F and a real phone can.
