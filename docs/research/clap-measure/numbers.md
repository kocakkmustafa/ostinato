# Clap and tap measurement: numbers

Written by `tools/clap_measure/clap_measure_test.dart`; do not edit by hand. Delay and scatter are in ms: delay = median of (time the app took) minus (true start), scatter = 90th percentile of the distance from that median. Unless a table says otherwise: 60 BPM, quarter notes, room noise -50 dBFS, click -20 dBFS and hit peak -12 dBFS at the microphone.

## Room noise

| Sound | Noise dBFS | Heard | Delay | Scatter |
|---|---|---|---|---|
| hand clap, recorded | -70 | 100 % (48/48) | -10 | 3 |
| hand clap, recorded | -50 | 100 % (48/48) | -10 | 3 |
| hand clap, recorded | -40 | 100 % (48/48) | -8 | 3 |
| hand clap, recorded | -30 | 85 % (41/48) | -6 | 4 |
| hand clap, recorded | -20 | 63 % (30/48) | -4 | 122 |
| hand clap, made up | -70 | 100 % (48/48) | -8 | 2 |
| hand clap, made up | -50 | 100 % (48/48) | -7 | 3 |
| hand clap, made up | -40 | 100 % (48/48) | -5 | 3 |
| hand clap, made up | -30 | 77 % (37/48) | -3 | 4 |
| hand clap, made up | -20 | 48 % (23/48) | 31 | 160 |
| knock on wood or table, recorded | -70 | 100 % (48/48) | -10 | 4 |
| knock on wood or table, recorded | -50 | 100 % (48/48) | -9 | 4 |
| knock on wood or table, recorded | -40 | 100 % (48/48) | -8 | 10 |
| knock on wood or table, recorded | -30 | 100 % (48/48) | -5 | 11 |
| knock on wood or table, recorded | -20 | 69 % (33/48) | -3 | 124 |
| knock on wood or table, made up | -70 | 100 % (48/48) | -10 | 3 |
| knock on wood or table, made up | -50 | 100 % (48/48) | -10 | 3 |
| knock on wood or table, made up | -40 | 100 % (48/48) | -10 | 3 |
| knock on wood or table, made up | -30 | 83 % (40/48) | -8 | 4 |
| knock on wood or table, made up | -20 | 54 % (26/48) | -3 | 127 |
| hand drum, recorded | -70 | 100 % (72/72) | -10 | 4 |
| hand drum, recorded | -50 | 100 % (72/72) | -9 | 3 |
| hand drum, recorded | -40 | 100 % (72/72) | -8 | 3 |
| hand drum, recorded | -30 | 99 % (71/72) | -6 | 4 |
| hand drum, recorded | -20 | 64 % (46/72) | -4 | 125 |
| hand drum, made up | -70 | 100 % (48/48) | -11 | 3 |
| hand drum, made up | -50 | 100 % (48/48) | -11 | 3 |
| hand drum, made up | -40 | 100 % (48/48) | -10 | 3 |
| hand drum, made up | -30 | 100 % (48/48) | -9 | 3 |
| hand drum, made up | -20 | 88 % (42/48) | -7 | 114 |

## Quiet hits

| Sound | Hit peak dBFS | Noise dBFS | Heard | Delay | Scatter |
|---|---|---|---|---|---|
| hand clap, recorded | -24 | -70 | 92 % (44/48) | -8 | 4 |
| hand clap, recorded | -24 | -50 | 83 % (40/48) | -6 | 3 |
| hand clap, recorded | -30 | -70 | 79 % (38/48) | -6 | 4 |
| hand clap, recorded | -30 | -50 | 54 % (26/48) | -4 | 4 |
| hand clap, recorded | -36 | -70 | 44 % (21/48) | -5 | 3 |
| hand clap, recorded | -36 | -50 | 10 % (5/48) | -4 | 3 |
| hand clap, recorded | -42 | -70 | 0 % (0/48) | - | - |
| hand clap, recorded | -42 | -50 | 0 % (0/48) | - | - |
| hand clap, made up | -24 | -70 | 100 % (48/48) | -5 | 3 |
| hand clap, made up | -24 | -50 | 100 % (48/48) | -3 | 3 |
| hand clap, made up | -30 | -70 | 100 % (48/48) | -4 | 3 |
| hand clap, made up | -30 | -50 | 10 % (5/48) | -1 | 4 |
| hand clap, made up | -36 | -70 | 0 % (0/48) | - | - |
| hand clap, made up | -36 | -50 | 0 % (0/48) | - | - |
| hand clap, made up | -42 | -70 | 0 % (0/48) | - | - |
| hand clap, made up | -42 | -50 | 0 % (0/48) | - | - |
| knock on wood or table, recorded | -24 | -70 | 100 % (48/48) | -7 | 11 |
| knock on wood or table, recorded | -24 | -50 | 100 % (48/48) | -6 | 11 |
| knock on wood or table, recorded | -30 | -70 | 94 % (45/48) | -6 | 10 |
| knock on wood or table, recorded | -30 | -50 | 75 % (36/48) | -5 | 11 |
| knock on wood or table, recorded | -36 | -70 | 60 % (29/48) | -6 | 3 |
| knock on wood or table, recorded | -36 | -50 | 15 % (7/48) | -5 | 5 |
| knock on wood or table, recorded | -42 | -70 | 0 % (0/48) | - | - |
| knock on wood or table, recorded | -42 | -50 | 0 % (0/48) | - | - |
| knock on wood or table, made up | -24 | -70 | 100 % (48/48) | -8 | 3 |
| knock on wood or table, made up | -24 | -50 | 81 % (39/48) | -8 | 3 |
| knock on wood or table, made up | -30 | -70 | 42 % (20/48) | -9 | 3 |
| knock on wood or table, made up | -30 | -50 | 10 % (5/48) | -8 | 3 |
| knock on wood or table, made up | -36 | -70 | 0 % (0/48) | - | - |
| knock on wood or table, made up | -36 | -50 | 0 % (0/48) | - | - |
| knock on wood or table, made up | -42 | -70 | 0 % (0/48) | - | - |
| knock on wood or table, made up | -42 | -50 | 0 % (0/48) | - | - |
| hand drum, recorded | -24 | -70 | 100 % (72/72) | -8 | 3 |
| hand drum, recorded | -24 | -50 | 100 % (72/72) | -6 | 3 |
| hand drum, recorded | -30 | -70 | 100 % (72/72) | -6 | 4 |
| hand drum, recorded | -30 | -50 | 90 % (65/72) | -4 | 4 |
| hand drum, recorded | -36 | -70 | 67 % (48/72) | -6 | 4 |
| hand drum, recorded | -36 | -50 | 8 % (6/72) | -1 | 5 |
| hand drum, recorded | -42 | -70 | 0 % (0/72) | - | - |
| hand drum, recorded | -42 | -50 | 0 % (0/72) | - | - |
| hand drum, made up | -24 | -70 | 100 % (48/48) | -9 | 3 |
| hand drum, made up | -24 | -50 | 100 % (48/48) | -8 | 3 |
| hand drum, made up | -30 | -70 | 100 % (48/48) | -8 | 2 |
| hand drum, made up | -30 | -50 | 100 % (48/48) | -7 | 3 |
| hand drum, made up | -36 | -70 | 48 % (23/48) | -8 | 3 |
| hand drum, made up | -36 | -50 | 4 % (2/48) | -3 | 3 |
| hand drum, made up | -42 | -70 | 0 % (0/48) | - | - |
| hand drum, made up | -42 | -50 | 0 % (0/48) | - | - |

## Tempo and eighth notes

| Sound | Line | Heard | Delay | Scatter |
|---|---|---|---|---|
| hand clap, recorded | quarters 100 | 100 % (48/48) | -9 | 3 |
| hand clap, recorded | eighths 60 | 96 % (46/48) | -9 | 4 |
| hand clap, recorded | eighths 80 | 94 % (45/48) | -9 | 4 |
| hand clap, recorded | eighths 100 | 88 % (42/48) | -10 | 4 |
| hand clap, made up | quarters 100 | 100 % (48/48) | -7 | 3 |
| hand clap, made up | eighths 60 | 100 % (48/48) | -7 | 3 |
| hand clap, made up | eighths 80 | 100 % (48/48) | -7 | 3 |
| hand clap, made up | eighths 100 | 100 % (48/48) | -6 | 3 |
| knock on wood or table, recorded | quarters 100 | 100 % (48/48) | -9 | 4 |
| knock on wood or table, recorded | eighths 60 | 100 % (48/48) | -9 | 4 |
| knock on wood or table, recorded | eighths 80 | 100 % (48/48) | -9 | 4 |
| knock on wood or table, recorded | eighths 100 | 100 % (48/48) | -9 | 3 |
| knock on wood or table, made up | quarters 100 | 100 % (48/48) | -9 | 3 |
| knock on wood or table, made up | eighths 60 | 100 % (48/48) | -10 | 3 |
| knock on wood or table, made up | eighths 80 | 100 % (48/48) | -10 | 3 |
| knock on wood or table, made up | eighths 100 | 100 % (48/48) | -10 | 3 |
| hand drum, recorded | quarters 100 | 100 % (72/72) | -9 | 3 |
| hand drum, recorded | eighths 60 | 100 % (80/80) | -9 | 3 |
| hand drum, recorded | eighths 80 | 100 % (80/80) | -9 | 3 |
| hand drum, recorded | eighths 100 | 100 % (80/80) | -9 | 4 |
| hand drum, made up | quarters 100 | 100 % (48/48) | -11 | 3 |
| hand drum, made up | eighths 60 | 100 % (48/48) | -11 | 3 |
| hand drum, made up | eighths 80 | 100 % (48/48) | -11 | 3 |
| hand drum, made up | eighths 100 | 100 % (48/48) | -10 | 3 |

## Click level with hits

| Sound | Noise dBFS | Click at microphone | Heard | Delay | Scatter |
|---|---|---|---|---|---|
| hand clap, recorded | -50 | none | 100 % (48/48) | -10 | 3 |
| hand clap, recorded | -50 | -20 dBFS | 100 % (48/48) | -10 | 3 |
| hand clap, recorded | -50 | -6 dBFS | 100 % (48/48) | -10 | 3 |
| hand clap, recorded | -50 | 0 dBFS | 100 % (48/48) | -10 | 3 |
| hand clap, recorded | -30 | none | 85 % (41/48) | -6 | 4 |
| hand clap, recorded | -30 | -20 dBFS | 85 % (41/48) | -6 | 4 |
| hand clap, recorded | -30 | -6 dBFS | 85 % (41/48) | -6 | 4 |
| hand clap, recorded | -30 | 0 dBFS | 85 % (41/48) | -6 | 4 |
| hand clap, made up | -50 | none | 100 % (48/48) | -7 | 3 |
| hand clap, made up | -50 | -20 dBFS | 100 % (48/48) | -7 | 3 |
| hand clap, made up | -50 | -6 dBFS | 100 % (48/48) | -7 | 3 |
| hand clap, made up | -50 | 0 dBFS | 100 % (48/48) | -7 | 3 |
| hand clap, made up | -30 | none | 77 % (37/48) | -3 | 4 |
| hand clap, made up | -30 | -20 dBFS | 77 % (37/48) | -3 | 4 |
| hand clap, made up | -30 | -6 dBFS | 77 % (37/48) | -3 | 4 |
| hand clap, made up | -30 | 0 dBFS | 77 % (37/48) | -3 | 4 |
| knock on wood or table, recorded | -50 | none | 100 % (48/48) | -9 | 4 |
| knock on wood or table, recorded | -50 | -20 dBFS | 100 % (48/48) | -9 | 4 |
| knock on wood or table, recorded | -50 | -6 dBFS | 100 % (48/48) | -9 | 4 |
| knock on wood or table, recorded | -50 | 0 dBFS | 100 % (48/48) | -9 | 4 |
| knock on wood or table, recorded | -30 | none | 100 % (48/48) | -5 | 11 |
| knock on wood or table, recorded | -30 | -20 dBFS | 100 % (48/48) | -5 | 11 |
| knock on wood or table, recorded | -30 | -6 dBFS | 100 % (48/48) | -5 | 11 |
| knock on wood or table, recorded | -30 | 0 dBFS | 100 % (48/48) | -5 | 11 |
| knock on wood or table, made up | -50 | none | 100 % (48/48) | -10 | 3 |
| knock on wood or table, made up | -50 | -20 dBFS | 100 % (48/48) | -10 | 3 |
| knock on wood or table, made up | -50 | -6 dBFS | 100 % (48/48) | -10 | 3 |
| knock on wood or table, made up | -50 | 0 dBFS | 100 % (48/48) | -10 | 3 |
| knock on wood or table, made up | -30 | none | 83 % (40/48) | -8 | 4 |
| knock on wood or table, made up | -30 | -20 dBFS | 83 % (40/48) | -8 | 4 |
| knock on wood or table, made up | -30 | -6 dBFS | 83 % (40/48) | -8 | 4 |
| knock on wood or table, made up | -30 | 0 dBFS | 83 % (40/48) | -8 | 4 |
| hand drum, recorded | -50 | none | 100 % (72/72) | -9 | 3 |
| hand drum, recorded | -50 | -20 dBFS | 100 % (72/72) | -9 | 3 |
| hand drum, recorded | -50 | -6 dBFS | 100 % (72/72) | -9 | 3 |
| hand drum, recorded | -50 | 0 dBFS | 100 % (72/72) | -9 | 3 |
| hand drum, recorded | -30 | none | 99 % (71/72) | -6 | 4 |
| hand drum, recorded | -30 | -20 dBFS | 99 % (71/72) | -6 | 4 |
| hand drum, recorded | -30 | -6 dBFS | 99 % (71/72) | -6 | 4 |
| hand drum, recorded | -30 | 0 dBFS | 99 % (71/72) | -6 | 4 |
| hand drum, made up | -50 | none | 100 % (48/48) | -11 | 3 |
| hand drum, made up | -50 | -20 dBFS | 100 % (48/48) | -11 | 3 |
| hand drum, made up | -50 | -6 dBFS | 100 % (48/48) | -11 | 3 |
| hand drum, made up | -50 | 0 dBFS | 100 % (48/48) | -11 | 3 |
| hand drum, made up | -30 | none | 100 % (48/48) | -9 | 3 |
| hand drum, made up | -30 | -20 dBFS | 100 % (48/48) | -9 | 3 |
| hand drum, made up | -30 | -6 dBFS | 100 % (48/48) | -9 | 3 |
| hand drum, made up | -30 | 0 dBFS | 100 % (48/48) | -9 | 3 |

## Nobody claps

| Noise dBFS | Click at microphone | Beats taken as heard |
|---|---|---|
| -70 | none | 0 % (0/32) |
| -70 | -20 dBFS | 0 % (0/32) |
| -70 | -6 dBFS | 0 % (0/32) |
| -70 | 0 dBFS | 0 % (0/32) |
| -50 | none | 0 % (0/32) |
| -50 | -20 dBFS | 0 % (0/32) |
| -50 | -6 dBFS | 0 % (0/32) |
| -50 | 0 dBFS | 0 % (0/32) |
| -30 | none | 13 % (4/32) |
| -30 | -20 dBFS | 13 % (4/32) |
| -30 | -6 dBFS | 13 % (4/32) |
| -30 | 0 dBFS | 13 % (4/32) |
| -20 | none | 38 % (12/32) |
| -20 | -20 dBFS | 38 % (12/32) |
| -20 | -6 dBFS | 38 % (12/32) |
| -20 | 0 dBFS | 38 % (12/32) |

## Verdicts (2 of 8 hits off by the window plus 60 ms; 6 runs)

| Sound | Noise dBFS | Level | On-time hits counted on time | Off hits counted off | Runs passed (6 of 8 on time) |
|---|---|---|---|---|---|
| hand clap, recorded | -50 | 1 | 100 % (36/36) | 100 % (12/12) | 6/6 |
| hand clap, recorded | -50 | 2 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| hand clap, recorded | -50 | 3 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| hand clap, recorded | -50 | 4 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| hand clap, recorded | -30 | 1 | 100 % (30/30) | 92 % (11/12) | 3/6 |
| hand clap, recorded | -30 | 2 | 100 % (30/30) | 88 % (7/8) | 1/6 |
| hand clap, recorded | -30 | 3 | 100 % (30/30) | 89 % (8/9) | 3/6 |
| hand clap, recorded | -30 | 4 | 100 % (30/30) | 86 % (6/7) | 1/6 |
| hand clap, made up | -50 | 1 | 100 % (36/36) | 100 % (12/12) | 6/6 |
| hand clap, made up | -50 | 2 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| hand clap, made up | -50 | 3 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| hand clap, made up | -50 | 4 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| hand clap, made up | -30 | 1 | 100 % (27/27) | 100 % (9/9) | 0/6 |
| hand clap, made up | -30 | 2 | 100 % (27/27) | 100 % (6/6) | 0/6 |
| hand clap, made up | -30 | 3 | 100 % (27/27) | 100 % (5/5) | 0/6 |
| hand clap, made up | -30 | 4 | 100 % (27/27) | 100 % (4/4) | 0/6 |
| knock on wood or table, recorded | -50 | 1 | 100 % (36/36) | 100 % (12/12) | 6/6 |
| knock on wood or table, recorded | -50 | 2 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| knock on wood or table, recorded | -50 | 3 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| knock on wood or table, recorded | -50 | 4 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| knock on wood or table, recorded | -30 | 1 | 100 % (36/36) | 100 % (12/12) | 6/6 |
| knock on wood or table, recorded | -30 | 2 | 100 % (36/36) | 100 % (10/10) | 2/6 |
| knock on wood or table, recorded | -30 | 3 | 100 % (36/36) | 100 % (10/10) | 2/6 |
| knock on wood or table, recorded | -30 | 4 | 100 % (36/36) | 100 % (10/10) | 2/6 |
| knock on wood or table, made up | -50 | 1 | 100 % (36/36) | 100 % (12/12) | 6/6 |
| knock on wood or table, made up | -50 | 2 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| knock on wood or table, made up | -50 | 3 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| knock on wood or table, made up | -50 | 4 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| knock on wood or table, made up | -30 | 1 | 100 % (30/30) | 100 % (11/11) | 2/6 |
| knock on wood or table, made up | -30 | 2 | 100 % (30/30) | 100 % (8/8) | 0/6 |
| knock on wood or table, made up | -30 | 3 | 100 % (30/30) | 100 % (6/6) | 2/6 |
| knock on wood or table, made up | -30 | 4 | 100 % (30/30) | 100 % (7/7) | 1/6 |
| hand drum, recorded | -50 | 1 | 100 % (36/36) | 100 % (12/12) | 6/6 |
| hand drum, recorded | -50 | 2 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| hand drum, recorded | -50 | 3 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| hand drum, recorded | -50 | 4 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| hand drum, recorded | -30 | 1 | 100 % (36/36) | 100 % (11/11) | 6/6 |
| hand drum, recorded | -30 | 2 | 100 % (36/36) | 100 % (11/11) | 1/6 |
| hand drum, recorded | -30 | 3 | 100 % (36/36) | 100 % (10/10) | 2/6 |
| hand drum, recorded | -30 | 4 | 100 % (36/36) | 100 % (10/10) | 0/6 |
| hand drum, made up | -50 | 1 | 100 % (36/36) | 100 % (12/12) | 6/6 |
| hand drum, made up | -50 | 2 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| hand drum, made up | -50 | 3 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| hand drum, made up | -50 | 4 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| hand drum, made up | -30 | 1 | 100 % (36/36) | 100 % (12/12) | 6/6 |
| hand drum, made up | -30 | 2 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| hand drum, made up | -30 | 3 | 100 % (36/36) | 100 % (12/12) | 0/6 |
| hand drum, made up | -30 | 4 | 100 % (36/36) | 100 % (12/12) | 0/6 |

## Clapping without listening to the beat (hits at an even pace, 6 runs)

| Sound | One hit every | Level | Runs passed | On time, share of beats |
|---|---|---|---|---|
| hand clap, recorded | 170 ms | 1 | 4/6 | 77 % (37/48) |
| hand clap, recorded | 170 ms | 2 | 2/6 | 71 % (34/48) |
| hand clap, recorded | 170 ms | 3 | 0/6 | 60 % (29/48) |
| hand clap, recorded | 170 ms | 4 | 0/6 | 50 % (24/48) |
| hand clap, recorded | 330 ms | 1 | 5/6 | 90 % (43/48) |
| hand clap, recorded | 330 ms | 2 | 5/6 | 90 % (43/48) |
| hand clap, recorded | 330 ms | 3 | 5/6 | 90 % (43/48) |
| hand clap, recorded | 330 ms | 4 | 5/6 | 90 % (43/48) |
| hand clap, recorded | 730 ms | 1 | 0/6 | 27 % (13/48) |
| hand clap, recorded | 730 ms | 2 | 0/6 | 19 % (9/48) |
| hand clap, recorded | 730 ms | 3 | 0/6 | 19 % (9/48) |
| hand clap, recorded | 730 ms | 4 | 0/6 | 15 % (7/48) |
| hand clap, made up | 170 ms | 1 | 6/6 | 100 % (48/48) |
| hand clap, made up | 170 ms | 2 | 6/6 | 94 % (45/48) |
| hand clap, made up | 170 ms | 3 | 0/6 | 75 % (36/48) |
| hand clap, made up | 170 ms | 4 | 0/6 | 54 % (26/48) |
| hand clap, made up | 330 ms | 1 | 5/6 | 83 % (40/48) |
| hand clap, made up | 330 ms | 2 | 5/6 | 83 % (40/48) |
| hand clap, made up | 330 ms | 3 | 5/6 | 83 % (40/48) |
| hand clap, made up | 330 ms | 4 | 5/6 | 83 % (40/48) |
| hand clap, made up | 730 ms | 1 | 0/6 | 27 % (13/48) |
| hand clap, made up | 730 ms | 2 | 0/6 | 15 % (7/48) |
| hand clap, made up | 730 ms | 3 | 0/6 | 15 % (7/48) |
| hand clap, made up | 730 ms | 4 | 0/6 | 15 % (7/48) |
| knock on wood or table, recorded | 170 ms | 1 | 0/6 | 56 % (27/48) |
| knock on wood or table, recorded | 170 ms | 2 | 0/6 | 48 % (23/48) |
| knock on wood or table, recorded | 170 ms | 3 | 0/6 | 46 % (22/48) |
| knock on wood or table, recorded | 170 ms | 4 | 0/6 | 33 % (16/48) |
| knock on wood or table, recorded | 330 ms | 1 | 5/6 | 77 % (37/48) |
| knock on wood or table, recorded | 330 ms | 2 | 5/6 | 77 % (37/48) |
| knock on wood or table, recorded | 330 ms | 3 | 5/6 | 77 % (37/48) |
| knock on wood or table, recorded | 330 ms | 4 | 5/6 | 77 % (37/48) |
| knock on wood or table, recorded | 730 ms | 1 | 0/6 | 25 % (12/48) |
| knock on wood or table, recorded | 730 ms | 2 | 0/6 | 23 % (11/48) |
| knock on wood or table, recorded | 730 ms | 3 | 0/6 | 17 % (8/48) |
| knock on wood or table, recorded | 730 ms | 4 | 0/6 | 15 % (7/48) |
| knock on wood or table, made up | 170 ms | 1 | 6/6 | 100 % (48/48) |
| knock on wood or table, made up | 170 ms | 2 | 6/6 | 90 % (43/48) |
| knock on wood or table, made up | 170 ms | 3 | 0/6 | 73 % (35/48) |
| knock on wood or table, made up | 170 ms | 4 | 0/6 | 54 % (26/48) |
| knock on wood or table, made up | 330 ms | 1 | 5/6 | 94 % (45/48) |
| knock on wood or table, made up | 330 ms | 2 | 5/6 | 94 % (45/48) |
| knock on wood or table, made up | 330 ms | 3 | 5/6 | 94 % (45/48) |
| knock on wood or table, made up | 330 ms | 4 | 5/6 | 94 % (45/48) |
| knock on wood or table, made up | 730 ms | 1 | 0/6 | 27 % (13/48) |
| knock on wood or table, made up | 730 ms | 2 | 0/6 | 19 % (9/48) |
| knock on wood or table, made up | 730 ms | 3 | 0/6 | 19 % (9/48) |
| knock on wood or table, made up | 730 ms | 4 | 0/6 | 15 % (7/48) |
| hand drum, recorded | 170 ms | 1 | 6/6 | 94 % (45/48) |
| hand drum, recorded | 170 ms | 2 | 4/6 | 83 % (40/48) |
| hand drum, recorded | 170 ms | 3 | 0/6 | 71 % (34/48) |
| hand drum, recorded | 170 ms | 4 | 0/6 | 56 % (27/48) |
| hand drum, recorded | 330 ms | 1 | 5/6 | 94 % (45/48) |
| hand drum, recorded | 330 ms | 2 | 5/6 | 94 % (45/48) |
| hand drum, recorded | 330 ms | 3 | 5/6 | 94 % (45/48) |
| hand drum, recorded | 330 ms | 4 | 5/6 | 94 % (45/48) |
| hand drum, recorded | 730 ms | 1 | 0/6 | 27 % (13/48) |
| hand drum, recorded | 730 ms | 2 | 0/6 | 19 % (9/48) |
| hand drum, recorded | 730 ms | 3 | 0/6 | 19 % (9/48) |
| hand drum, recorded | 730 ms | 4 | 0/6 | 15 % (7/48) |
| hand drum, made up | 170 ms | 1 | 6/6 | 100 % (48/48) |
| hand drum, made up | 170 ms | 2 | 6/6 | 94 % (45/48) |
| hand drum, made up | 170 ms | 3 | 0/6 | 71 % (34/48) |
| hand drum, made up | 170 ms | 4 | 0/6 | 50 % (24/48) |
| hand drum, made up | 330 ms | 1 | 5/6 | 94 % (45/48) |
| hand drum, made up | 330 ms | 2 | 5/6 | 94 % (45/48) |
| hand drum, made up | 330 ms | 3 | 5/6 | 94 % (45/48) |
| hand drum, made up | 330 ms | 4 | 5/6 | 94 % (45/48) |
| hand drum, made up | 730 ms | 1 | 0/6 | 27 % (13/48) |
| hand drum, made up | 730 ms | 2 | 0/6 | 19 % (9/48) |
| hand drum, made up | 730 ms | 3 | 0/6 | 19 % (9/48) |
| hand drum, made up | 730 ms | 4 | 0/6 | 15 % (7/48) |

## A line with rests (a hit on every beat, the rests too; 6 runs)

| Sound | Level | Runs passed | Written notes on time |
|---|---|---|---|
| hand clap, recorded | 1 | 6/6 | 100 % (24/24) |
| hand clap, recorded | 2 | 6/6 | 100 % (24/24) |
| hand clap, recorded | 3 | 6/6 | 100 % (24/24) |
| hand clap, recorded | 4 | 6/6 | 100 % (24/24) |
| hand clap, made up | 1 | 6/6 | 100 % (24/24) |
| hand clap, made up | 2 | 6/6 | 100 % (24/24) |
| hand clap, made up | 3 | 6/6 | 100 % (24/24) |
| hand clap, made up | 4 | 6/6 | 100 % (24/24) |
| knock on wood or table, recorded | 1 | 6/6 | 100 % (24/24) |
| knock on wood or table, recorded | 2 | 6/6 | 100 % (24/24) |
| knock on wood or table, recorded | 3 | 6/6 | 100 % (24/24) |
| knock on wood or table, recorded | 4 | 6/6 | 100 % (24/24) |
| knock on wood or table, made up | 1 | 6/6 | 100 % (24/24) |
| knock on wood or table, made up | 2 | 6/6 | 100 % (24/24) |
| knock on wood or table, made up | 3 | 6/6 | 100 % (24/24) |
| knock on wood or table, made up | 4 | 6/6 | 100 % (24/24) |
| hand drum, recorded | 1 | 6/6 | 100 % (24/24) |
| hand drum, recorded | 2 | 6/6 | 100 % (24/24) |
| hand drum, recorded | 3 | 6/6 | 100 % (24/24) |
| hand drum, recorded | 4 | 6/6 | 100 % (24/24) |
| hand drum, made up | 1 | 6/6 | 100 % (24/24) |
| hand drum, made up | 2 | 6/6 | 100 % (24/24) |
| hand drum, made up | 3 | 6/6 | 100 % (24/24) |
| hand drum, made up | 4 | 6/6 | 100 % (24/24) |
