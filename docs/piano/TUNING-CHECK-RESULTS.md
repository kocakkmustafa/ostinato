# Piano tuning check: results (O2-164)

Measured 2026-12-26 against `TUNING-CHECK-LIMITS.md`, which was committed
before the first measurement (`b29e17cf`) and has not changed since.

**In one line:** on made-up sounds the check meets every limit. Class F, the
recorded real piano, is **not measured**, so nothing here shows that the check
works on a real piano. No phone and no piano in a room was tried.

## Classes of the limits document

`flutter test tool/piano_tuning/measure_test.dart`

| Class | cases | shown | median error | largest error | within 5 |
|---|---|---|---|---|---|
| A clean 69 | 36 | 36 | 0.16 | 0.28 | 36 |
| A clean 60 | 36 | 36 | 0.32 | 0.50 | 36 |
| A clean 48 | 36 | 36 | 0.69 | 0.71 | 36 |
| B phone 69 | 36 | 36 | 0.09 | 0.32 | 36 |
| B phone 60 | 36 | 36 | 0.14 | 0.38 | 36 |
| B phone 48 | 36 | 36 | 0.44 | 0.70 | 36 |
| C whole check | 36 | 36 | 0.07 | 0.35 | 36 |

- D wrong key taken: 0 of 54
- E number without a key: 0 of 30
- F AF-R002-piano-c3: file not on this computer, not measured
- F AF-R003-piano-c4: file not on this computer, not measured
- F AF-R004-piano-a4: file not on this computer, not measured

"Shown" is the number of cases in which the check gave a value; errors are in
cents against the pitch the sound was made with.

| Class | Limit | Result |
|---|---|---|
| A | 95 % shown, all within 5 cents | met |
| B | 80 % shown, 99 % within 5, none beyond 10 cents | met |
| C | 80 % shown, all within 5 cents | met |
| D | no wrong key taken | met |
| E | no number without a key | met |
| F | 3 of 3, inside the tolerance of each fixture | **not measured, open** |

Class F needs three recordings (AF-R002, R003, R004) that are not in the
repository; `tool/fetch_audio_fixtures.sh` fetches them. They were not on the
computer that measured, and nothing was downloaded for it. With the files in
`fixtures/audio-real/` the same command measures them. Until then the class
counts as open, and it is on the list of what is missing before the piano
course opens.

## Slower phones

The page looks at the sound every 250 ms. A phone that needs longer for one
look gets fewer looks at each key, and two confident ones in a row are needed.
The limits document has no class for this. The first version kept 1.6 seconds of
sound, like the guitar tuner. The same sounds as in C, looked at less often,
showed that a phone with one look every 350, 400 or 700 ms then finished none of
its 36 checks. So the check now keeps 3 seconds and reads a held key further
into its sound. The classes above were measured again on that final version. No
limit was moved.

| Buffer | Look every | whole checks | complete | "not sure" shown |
|---|---|---|---|---|
| 1600 ms | 350 ms | 36 | 0 | 708 |
| 3000 ms | 250 ms | 36 | 36 | 18 |
| 3000 ms | 300 ms | 36 | 36 | 18 |
| 3000 ms | 350 ms | 36 | 36 | 12 |
| 3000 ms | 400 ms | 36 | 36 | 15 |
| 3000 ms | 500 ms | 36 | 36 | 3 |
| 3000 ms | 700 ms | 36 | 36 | 10 |
| 3000 ms | 900 ms | 36 | 29 | 55 |

"Not sure shown" counts the looks after which the page says that it could not
hear the key clearly.

With one look every 700 ms or faster all 36 checks end. With one every 900 ms
seven of 36 do not: the page says that a key could not be heard clearly, and the
person can hold it again or stop. How long a real phone needs for one look is
not measured.

## What the made-up sounds leave out

Three strings per key, slightly out of unison, with stiffness, a room, noise
and an automatic microphone level. Not in them: a real hammer and soundboard,
a badly voiced or very old piano, a real phone microphone, a noisy home, the
speed of a real phone.
