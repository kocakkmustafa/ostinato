# Note beginnings on GuitarSet: what `measure_test.dart` prints

Measured 2026-12-31 with the wider model of `train_strum.py`. **Not accepted:**
the limit (F1 at least 0.90, at most 10 % missed, strummed chords included) is
not met. All recordings merged: F1 0.897, missed 9.0 % (never-used players 0.883,
9.8 %). Strummed alone: F1 0.875, missed 12.7 %. Single notes lose F1 against the
model on `main` (all solos 0.946 to 0.926). Recordings, not a phone.

```
360 recordings in the directory
labels: each string
labels: each string
the 60 solos                         before n=60 F1 0.733 missed 40.8 % (2285/5603) extra 127
the 60 solos                         after  n=60 F1 0.904 missed 9.1 % (511/5603) extra 574
the 60, players 00-02 (trained on)   before n=30 F1 0.672 missed 48.8 % (1606/3290) extra 39
the 60, players 00-02 (trained on)   after  n=30 F1 0.899 missed 12.1 % (397/3290) extra 252
the 60, players 03-05 (never used)   before n=30 F1 0.810 missed 29.4 % (679/2313) extra 88
the 60, players 03-05 (never used)   after  n=30 F1 0.910 missed 4.9 % (114/2313) extra 322
all solos                            before n=180 F1 0.730 missed 41.2 % (6953/16861) extra 380
all solos                            after  n=180 F1 0.903 missed 8.9 % (1501/16861) extra 1795
all solos, players 03-05             before n=90 F1 0.793 missed 31.8 % (2355/7399) extra 276
all solos, players 03-05             after  n=90 F1 0.899 missed 7.3 % (543/7399) extra 990
all strummed (comp)                  before n=180 F1 0.249 missed 85.6 % (39066/45615) extra 504
all strummed (comp)                  after  n=180 F1 0.573 missed 58.1 % (26480/45615) extra 2066
all recordings                       before n=360 F1 0.412 missed 73.7 % (46019/62476) extra 884
all recordings                       after  n=360 F1 0.684 missed 44.8 % (27981/62476) extra 3861
all recordings, players 03-05        before n=180 F1 0.461 missed 69.5 % (19696/28326) extra 524
labels: closer than 30 ms merged
all recordings, players 03-05        after  n=180 F1 0.684 missed 44.1 % (12491/28326) extra 2165
labels: closer than 30 ms merged
the 60 solos                         before n=60 F1 0.759 missed 37.3 % (1975/5293) extra 127
the 60 solos                         after  n=60 F1 0.929 missed 3.9 % (205/5293) extra 578
the 60, players 00-02 (trained on)   before n=30 F1 0.713 missed 43.9 % (1318/3002) extra 39
the 60, players 00-02 (trained on)   after  n=30 F1 0.940 missed 3.8 % (113/3002) extra 256
the 60, players 03-05 (never used)   before n=30 F1 0.814 missed 28.7 % (657/2291) extra 88
the 60, players 03-05 (never used)   after  n=30 F1 0.914 missed 4.0 % (92/2291) extra 322
all solos                            before n=180 F1 0.754 missed 38.1 % (6088/15996) extra 380
all solos                            after  n=180 F1 0.926 missed 4.1 % (648/15996) extra 1807
all solos, players 03-05             before n=90 F1 0.807 missed 29.8 % (2141/7185) extra 276
all solos, players 03-05             after  n=90 F1 0.912 missed 4.6 % (331/7185) extra 992
all strummed (comp)                  before n=180 F1 0.462 missed 69.2 % (14747/21296) extra 504
all strummed (comp)                  after  n=180 F1 0.875 missed 12.7 % (2705/21296) extra 2610
all recordings                       before n=360 F1 0.602 missed 55.9 % (20835/37292) extra 884
all recordings                       after  n=360 F1 0.897 missed 9.0 % (3353/37292) extra 4417
all recordings, players 03-05        before n=180 F1 0.654 missed 49.9 % (8608/17238) extra 524
all recordings, players 03-05        after  n=180 F1 0.883 missed 9.8 % (1688/17238) extra 2450
```
