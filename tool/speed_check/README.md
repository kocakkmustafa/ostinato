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
- `open` and `list_*` end when the page is built; its first raster is not in the number.
- A frame counts only its own build and raster. Work between two frames (sound, notes)
  makes a frame late without making it long, so the report also names the longest time
  from one frame to the next, without a limit.
- `scroll` needs 40 frames in each run and `practice` 600; fewer is no result.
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

## How it is measured
- With one command: `python3 tool/desk/desk.py speed` (`tool/desk/README.md`). Its steps:
- Build (never for a store): `flutter build apk --profile --target-platform <of the emulator>
  --dart-define=OSTINATO_SPEED_CHECK=true -t tool/speed_check/app.dart`; for the simulator
  `flutter build ios --simulator --debug` with the same define and entry file.
- `run.py` writes the hash of the app and the commit, installs it fresh (an app that is there is
  only removed with `--wipe`), starts it 24 times (0 prepares, 1 and 2 warm up, 3 to 22 count,
  23 runs `list_again`, `scroll` and `practice`), then `report.py <log>`, one
  finished log only. A debug build gets no verdict (exit 3).
- `open` on Android: from the system's own line "ActivityTaskManager: START" to the app's line
  after the first frame with the lesson, both stamped by the device log. `am start -W` ends at
  the first frame, which may still be the loading page, so it is not used.
- `list_*`: the real list page is pushed; the time ends when its first module stands.

State 2026-12-23: every scene reaches its end in the real screens without a device
(`test/speed_check_test.dart`, with longer scroll steps and short practice runs), and `run.py`
reads a made-up device log (`tools/test_speed_check_run.py`). Nothing ran on a device yet.
