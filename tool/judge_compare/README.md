# Measuring both practice judges (O2-145)

The Dart judge decides in the app. The Rust judge (`judge_practice_note`) gives
the same answers in tests; whether it should take over is decided with the
numbers from here (O2-168). Nothing here is part of a customer build: both ways
need `--dart-define=OSTINATO_JUDGE_COMPARE=true`, which no workflow, script or
store build sets (`test/judge_compare_test.dart`).

## The measurement
```sh
flutter run --profile --dart-define=OSTINATO_JUDGE_COMPARE=true \
  -t tool/judge_compare/app.dart -d <device> | tee /tmp/judge.log
python3 tool/judge_compare/report.py /tmp/judge.log
```
The screen says `OSTINATO_JUDGE running`, then `done`. The app uses no
microphone; its input is four recorded guitar notes (`recordings.dart`, made by
`make_recordings.py`), each judged in three ways: as the right note, as a note a
semitone off, and the way "wait for me" asks. The low E string of the recording is
about a third of a semitone flat, so one of the twelve answers is "could not hear".

`Bridge alone` is the Rust call with the same samples and the mark "the app was
audible": the judge then answers at once, so the copy of the samples and the way
back are what is left.

A simulator runs only debug builds, where Dart is slow: there only the answers
count, not the times. An emulator is not a phone either.

## While practising
A normal build with the define runs the Rust judge beside every note of a real
lesson and writes one `OSTINATO_JUDGE {"k":"live",...}` line each. The learner
always gets the Dart answer; an error, or no answer at all, stays in the log.
