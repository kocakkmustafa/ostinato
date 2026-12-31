# Measuring both practice judges (O2-145)

The Dart judge decides in the app. The Rust judge (`judge_practice_note`) gives
the same answers in tests; whether it should take over is decided with the
numbers from here (O2-168). Nothing here is part of a customer build: both ways
need `--dart-define=OSTINATO_JUDGE_COMPARE=true`, which only the desk's
script (`tool/desk/desk.py`) and the `judge-compare` workflow set, no store
build, and a release build ignores it (`test/judge_compare_test.dart`).

In the CI (`.github/workflows/judge-compare.yml`) the bench runs on an Android
emulator and an iPhone simulator, debug builds, for the answers only
(`OSTINATO_JUDGE_SHORT`): the job is red when the judges differ or the run is
not whole. The table is in the job's summary and log. No practised lesson there.

The whole round with one command, both systems, bench, lesson and new way:
`python3 tool/desk/desk.py judge` (`tool/desk/README.md`). By hand:

## The measurement
```sh
flutter run --profile --dart-define=OSTINATO_JUDGE_COMPARE=true \
  -t tool/judge_compare/app.dart -d <device> | tee /tmp/judge.log
python3 tool/judge_compare/report.py /tmp/judge.log
```
The screen says `OSTINATO_JUDGE running`, then, after some minutes, `done`. The app uses no
microphone; its input is four recorded guitar notes (`recordings.dart`, made by
`make_recordings.py`), each judged in three ways: as the right note, as a note a
semitone off, and the way "wait for me" asks. The low E string of the recording is
about a third of a semitone flat, so one of the twelve answers is "could not hear".

Limits of the input: 44.1 kHz (the app asks the phone for 48, so real windows hold
about 9 % more samples), and the room before the note is silent, so "too quiet" is
only covered by the shared test cases, not here. On a busy machine compare the two
judges with each other, not with a clock: every round runs both.

`Bridge alone` is the Rust call with the same samples and the mark "the app was
audible": the judge then answers at once, so the copy of the samples and the way
back are what is left.

A simulator runs only debug builds, where Dart is slow: there only the answers
count, not the times. An emulator is not a phone either.

Afterwards build the app once the usual way (`flutter build ...`) before anything is
archived in Xcode: Flutter keeps the last entry file and defines in a local file.

## While practising
`lesson.dart` plays the lesson by itself and is what `desk.py` starts. By hand:

A debug or profile build of the app with the define (not `flutter build` alone, that
is a release build) runs the Rust judge beside every note of a real
lesson and writes one `OSTINATO_JUDGE {"k":"live",...}` line each. The learner
always gets the Dart answer; an error, or a note that could not be compared because
the last answer was still missing, is written too, and so is every question before
it is asked. The decision below needs 40 heard notes or more per system, and every
line of the lesson: save the log before the device drops old lines. The made-up
microphone (debug builds only) plays the lesson where there is no guitar:
```sh
flutter run --debug --dart-define=OSTINATO_JUDGE_COMPARE=true \
  --dart-define=OSTINATO_FAKE_MIC=1 -d <device> | tee a-lesson.log
```

## The decision (O2-168)
```sh
python3 tool/judge_compare/decide.py --android a-bench.log a-lesson.log --ios i-bench.log i-lesson.log
```
It prints every condition with what was seen and ends with YES, NO or NOT DECIDED.
A YES does not switch anything. The switch is `ostinatoRustNoteJudge` in
`lib/app/ostinato_release_policy.dart`; `rust_first_judge.dart` then asks Rust first
and gives the Dart answer whenever the bridge fails. To try that way of judging in
your own debug or profile build without editing the file:
`--dart-define=OSTINATO_RUST_JUDGE=true` (a release build ignores it).
