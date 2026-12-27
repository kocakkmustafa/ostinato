# The desk's rounds, one command each

```sh
python3 tool/desk/desk.py speed --android emulator-5554 --ios <simulator id> --out <new folder>
```
`speed` (O2-113), `judge` (O2-145 and O2-168), `piano` (O2-165), `voice` (O2-157, no device),
`runs` (O2-067, O2-065: does a practice go on), `heard` (O2-070), `guitar` (O2-079, O2-096, O2-143, the app by hand with a made-up guitar),
`trial` (O2-155, O2-158, O2-162, O2-164: the closed courses to try by hand). One system alone is
allowed. The result is `RESULT.md` in the new folder, beside the logs, the tables and the pictures.

| Exit | Meaning |
|---|---|
| 0 | every part that gives a verdict passed; `RESULT.md` names above its table the parts without one (`ios-speed`: debug times) and a system that was not tried |
| 1 | a limit is exceeded or an answer is wrong: a finding, do not repeat until it passes |
| 2 | something was not measured: repeat that part |
| 3 | complete, but nothing with a verdict (debug times, the trial app) |
| 4 | the Mac was too busy at the start or the end: the number does not count |

## Rules
- The limits stand beside each measurement (`tool/speed_check/README.md`, `tool/judge_compare/decide.py`,
  `tool/piano_pilot/pilot.dart`, `tool/voice_pilot/LIMITS.md`). The script has none of its own.
- Load: 25 at the start and at the end for `speed` and `piano`. After the build the script waits up to
  half an hour for a calm Mac (`--wait <minutes>`). `judge` compares two judges with each other in
  every round, and `voice` counts notes and no time: the load is written down there, it decides nothing.
- Only a throw-away emulator or simulator, named by its own id. An app that is there is removed
  with its data only with `--wipe`.
- It builds from a clean worktree with 25 GB free. A fresh worktree is prepared once:
  `flutter pub get --enforce-lockfile && tool/fetch_pose_model.sh`; the script says so before it builds. To measure a package that is there already:
  `--app <part>=<path>` (`android-speed`, `ios-speed`, `android-bench`, `android-lesson`, `android-new`,
  the same with `ios-`, `android-piano`, `android-piano-profile`, `ios-piano`, `android-runs`, `ios-runs`, `android-heard`, `ios-heard`, `android-guitar`, `ios-guitar`,
  `android-trial`, `ios-trial`).
- `--only <part>` runs one part of a round (not of `judge`); `RESULT.md` names the parts left out.
- Never a release build. Afterwards one ordinary `flutter build` before anything is archived in Xcode.

## Where an iPhone simulator's lines come from
Since iOS 27 the console of `simctl launch` no longer shows what the app prints (seen on 2026-12-27). So
`simlog.py` follows the system log of that one simulator beside the console; a line that both have counts
once, a line from before the start or from another simulator does not count. All rounds here use it, and
`tool/speed_check/run.py` too. `<part>.log` holds the lines that were judged, `<part>-console.log` and
`<part>-system.log` what each source said (`ios-speed`: only the judged lines). A round without any line
ends after its fixed time (5 to 30 minutes; `speed`: 3 minutes, its last start 30) as NOT MEASURED and says so. The log
process is ended with the round, also when the script is stopped or killed; `log` ends itself after an hour
at the latest. Tried with made-up tools only,
not on a simulator yet.

## What a build changes, and what is put back
- `trial` adds the lessons and the words of the voice and piano courses to `pubspec.yaml` for the time
  of the build (`lessons.py`, behind the queue) and puts the file back byte for byte, also after a
  failure or a closed terminal. After a crash of the Mac or `kill -9`: `git checkout -- pubspec.yaml`.
- On an emulator "stay awake" is on during a round and as before afterwards; the app is stopped, except
  after `trial` and `guitar`.
- `ios-piano` and `ios-trial` give a COPY of the built app the background mode "audio" and sign it
  again: iOS allows the virtual keyboard only then. `ios/Runner/Info.plist` stays as it is.

- `android-piano-profile` lends the profile build the virtual keyboard of the debug build
  (`keyboard.py`, behind the queue) and takes it out again. After a crash of the Mac `git status` shows
  what is left in `android/app/src/profile`, where only the committed manifest belongs.

## The two builds of the piano
Written on 2026-12-27, before the profile build was ever measured. The debug build had failed one limit
that morning: key to finished frame, 95 of 100 at 101.3 ms, limit 50.0. That number stays as it is.
- **The limit is 50.0 ms in every build**, and the same 200 keys count, the first ones too.
- **On Android the profile build answers for the time from the key to the finished frame.** The question
  is what a player sees, and a player has compiled code; a debug build compiles while it runs and carries
  checks no user has. O2-113 judges its times in the profile build for the same reason. The pilot started
  in debug only because the virtual keyboard was in no other build.
- **The profile round has to pass whole**, not only this one part: loss, stuck keys, pedal, together, lesson.
- **The debug build need not hold this one limit for the row to close.** It is still measured, and `FAILED`
  is still written when it does not. Every other part has to pass in debug too (it did, 34 of 34).
- **If the profile build fails the limit, that is the finding.** It is not repeated until it passes. The
  lines `RUN 1` to `RUN 20` say for each key when the app had it, when its frame began and when it ended:
  slow only in the first runs, or late in the app, before its frame, or in building and drawing it. If
  they show no cause in the app, only a real phone answers.
- The iPhone simulator runs only debug builds. If its number holds the limit, that is an answer; if only
  this part fails there, a simulator cannot answer it and the test on a real iPhone does.

## The rounds
- `judge` runs three parts on each system: the bench, a lesson that plays itself until 48 notes were
  heard with both judges, and the same lesson judged in the new way, with a picture of the result; in
  the new way no note may have been answered by the Dart judge instead. Then `decide.py`.
- `runs` uses the real microphone and click: three practices of 60 s, then one that the script takes to
  the background for ten seconds. None may end by itself, the last has to wait paused and go on after
  "Continue". For the slow phone start the emulator with `-cores 2 -memory 2048`: the result names the
  cores and the memory it saw. A changed sound input is not tried: no command can do that.
  An emulator without sound gives the real microphone nothing. `--made-up-mic` builds the same runs with
  the microphone `guitar` uses, and the result says so:

  | Question | Real microphone needed? |
  |---|---|
  | does a practice go on for 60 s, three times | no |
  | background: paused, then on after "Continue" | no |
  | the same on a slow device class | no |
  | does the real microphone open, deliver and close, with the click beside it | yes: a phone or an emulator with sound |
  | a changed sound input (headphones in or out) | yes: a phone, by hand |

  With `--app` the package decides, not the option: the result goes by what the app wrote in its log.
  A start without an answer ends after a minute as NOT MEASURED, with the state the practice was in.
- `heard` plays one lesson twice by itself: with every second note missing (the page may show no
  accuracy and says that too little was heard) and whole (an accuracy). The closed card "listen, try,
  fix, repeat" may stand on neither. It reads these words off the page and takes a picture of both.
  Not checked by the script, to be looked at in the picture of the half run: no other number about the
  playing and no correction of a note.
- `guitar` is the normal app in debug with the made-up guitar (`OSTINATO_FAKE_MIC=1`), the welcome
  done and no server: start any timed lesson by hand and it plays along, one note in eight wrong and
  one missing. One bar of `gtr-s1-m02-02` is stored as left over from yesterday, so the stage offers
  it "from memory" at once, without changing the date of the device. The button TRIAL opens any
  guitar or ear lesson in the library itself; only on that page the lessons before it count as passed,
  nothing of it is stored, and the lesson keeps its real state. The device's own microphone is not used, so it proves nothing about listening.
- `trial` ends with the app open. The violet button TRIAL (it can be moved) opens every voice and piano
  lesson without locks, counts the lesson about stop signals as passed, connects a virtual keyboard with
  eight keys, and hides for 20 seconds for a picture. No account, no server.
- `voice` needs `vocadito.zip` or the folder `prep.py` made from it (`--data`; Bittner and others 2021, Zenodo 5578807, CC BY 4.0: name the
  authors wherever a number is used).

An emulator and a simulator are no phone. State 2026-12-25: tried with made-up output only
(`tools/test_desk.py`), no round ran on a device yet.
