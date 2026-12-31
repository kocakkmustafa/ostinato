# Note beginnings on GuitarSet: what `measure_test.dart` prints

Measured 2026-12-31. Recordings are not in the repository; the command and the
data are named at the head of `measure_test.dart`. Recordings, not a phone.

Limit of this work: F1 at least 0.90 and at most 10 % missed, on single notes
(the 60 solos of the earlier report).

- Met on the 60 solos, on all 180 solos, and on the solos of the players never
  used in training, labelled by each string.
- On the 30 of the 60 by the players used in training, 11.6 % are missed.
- **Not met on strummed playing.** By each string 61.1 % are missed; with labels
  closer than 30 ms merged, 17.5 % (F1 0.868). All 360 recordings together are
  therefore outside the limit (merged: 11.9 % missed).
- Strummed playing against `main` before this change (the `before` lines): by
  each string F1 0.249 to 0.547, missed 85.6 % to 61.1 %; merged F1 0.462 to
  0.868, missed 69.2 % to 17.5 %. Extra beginnings **rise**: 504 to 1458 by
  each string, 504 to 1624 merged.
- The app asks this detector for single notes only.

```
360 recordings in the directory
labels: each string
the 60 solos                         before n=60 F1 0.733 missed 40.8 % (2285/5603) extra 127
the 60 solos                         after  n=60 F1 0.922 missed 9.6 % (539/5603) extra 315
the 60, players 00-02 (trained on)   before n=30 F1 0.672 missed 48.8 % (1606/3290) extra 39
the 60, players 00-02 (trained on)   after  n=30 F1 0.921 missed 11.6 % (381/3290) extra 118
the 60, players 03-05 (never used)   before n=30 F1 0.810 missed 29.4 % (679/2313) extra 88
the 60, players 03-05 (never used)   after  n=30 F1 0.924 missed 6.8 % (158/2313) extra 197
all solos                            before n=180 F1 0.730 missed 41.2 % (6953/16861) extra 380
all solos                            after  n=180 F1 0.922 missed 9.4 % (1579/16861) extra 999
all solos, players 03-05             before n=90 F1 0.793 missed 31.8 % (2355/7399) extra 276
all solos, players 03-05             after  n=90 F1 0.911 missed 9.0 % (665/7399) extra 649
all strummed (comp)                  before n=180 F1 0.249 missed 85.6 % (39066/45615) extra 504
all strummed (comp)                  after  n=180 F1 0.547 missed 61.1 % (27888/45615) extra 1458
all recordings                       before n=360 F1 0.412 missed 73.7 % (46019/62476) extra 884
all recordings                       after  n=360 F1 0.674 missed 47.2 % (29467/62476) extra 2457
all recordings, players 03-05        before n=180 F1 0.461 missed 69.5 % (19696/28326) extra 524
all recordings, players 03-05        after  n=180 F1 0.672 missed 46.7 % (13238/28326) extra 1496
labels: closer than 30 ms merged
the 60 solos                         before n=60 F1 0.759 missed 37.3 % (1975/5293) extra 127
the 60 solos                         after  n=60 F1 0.948 missed 4.4 % (233/5293) extra 319
the 60, players 00-02 (trained on)   before n=30 F1 0.713 missed 43.9 % (1318/3002) extra 39
the 60, players 00-02 (trained on)   after  n=30 F1 0.964 missed 3.2 % (97/3002) extra 122
the 60, players 03-05 (never used)   before n=30 F1 0.814 missed 28.7 % (657/2291) extra 88
the 60, players 03-05 (never used)   after  n=30 F1 0.928 missed 5.9 % (136/2291) extra 197
all solos                            before n=180 F1 0.754 missed 38.1 % (6088/15996) extra 380
all solos                            after  n=180 F1 0.946 missed 4.5 % (721/15996) extra 1006
all solos, players 03-05             before n=90 F1 0.807 missed 29.8 % (2141/7185) extra 276
all solos, players 03-05             after  n=90 F1 0.924 missed 6.3 % (451/7185) extra 649
all strummed (comp)                  before n=180 F1 0.462 missed 69.2 % (14747/21296) extra 504
all strummed (comp)                  after  n=180 F1 0.868 missed 17.5 % (3735/21296) extra 1624
all recordings                       before n=360 F1 0.602 missed 55.9 % (20835/37292) extra 884
all recordings                       after  n=360 F1 0.903 missed 11.9 % (4456/37292) extra 2630
all recordings, players 03-05        before n=180 F1 0.654 missed 49.9 % (8608/17238) extra 524
all recordings, players 03-05        after  n=180 F1 0.887 missed 12.9 % (2231/17238) extra 1577
```
