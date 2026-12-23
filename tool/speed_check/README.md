# Opening, catalogue and practice drawing (O2-113)

Scenes, runs, warm-up, percentile and limits were fixed on 2026-12-23, before any
number was seen. A limit is not moved after a measurement: a scene over its limit
gets a narrow repair and is measured again with the same rules.

## Scenes
| Scene | What runs | Counted | Warm-up, not counted |
|---|---|---|---|
| `open` | the real start with a closed account address, second start of a guest who finished the welcome, until the stage shows its lesson | 20 cold starts, the app ended before each | 2 starts |
| `list_first` | the guitar course list, opened for the first time in a process | the one opening of each of the 20 starts | none |
| `list_again` | the same list, closed and opened again | 20 openings in one process | 2 openings |
| `scroll` | the list with every module open, from top to end and back, a fixed 400 px step each 250 ms | all frames of 5 passes | 1 pass |
| `practice` | one timed guitar lesson on the made-up microphone, 60 s | all frames of 5 runs | 1 run of 10 s |

## Numbers
- Times: median and p90 (nearest rank: the smallest value that 90 % do not exceed).
- Frames: build and raster time of each frame from Flutter's own frame timings; p90,
  p99 and the slowest. A frame counts by the longer of the two.
- Fewer runs than the table, a run without its end line, or a load of the Mac over 25
  at the start or the end: no result, run again.

## Limits (profile build, Android emulator)
| Scene | Limit |
|---|---|
| `open` | p90 at most 2500 ms, none at 5000 ms or more |
| `list_first` | p90 at most 1000 ms |
| `list_again` | p90 at most 300 ms |
| `scroll`, `practice` | p90 at most 16.7 ms, p99 at most 33.3 ms, no frame over 700 ms |

5000 ms (cold start) and 700 ms (frozen frame) are the marks Android vitals uses;
16.7 ms is one frame at 60 Hz. The others are our own choice.

## What it cannot show
The iPhone simulator runs only debug builds: there the scenes must reach their end,
the times are written down without a verdict. An emulator is no phone. Battery and
heat cannot be shown on either.

State 2026-12-23: these rules and `report.py` exist; the app that writes the
`OSTINATO_SPEED` lines and the script that starts it are not written yet.
