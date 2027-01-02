# Clap and tap measurement

Measures how well the app hears hand claps, knocks on wood and hand drum hits
in a clapping run. It only reads the app.

The path is the app's own: `PracticeSessionController` with its capture buffer
and click filter, `judgeNote` for rhythm events, the timing reference and the
pass rule. Only the microphone and the metronome output are replaced.

From a clean clone, in the repository root:

    flutter pub get
    ./tool/fetch_pose_model.sh    # the tests need this app asset
    flutter test tools/clap_measure/clap_measure_test.dart   # checks only
    python3 -I tools/clap_measure/fetch_sounds.py /some/dir  # about 113 MB
    CLAP_DATA=/some/dir CLAP_OUT=$PWD/docs/research/clap-measure/numbers.md \
      flutter test tools/clap_measure/clap_measure_test.dart

The full run takes about a quarter of an hour. No audio is committed. The tests
are not part of the repository checks; run them by hand after a change here or
in the app's onset search.

- `sounds.json`: every recording used, with author, licence and link.
- `sounds.dart`: recorded and made-up hits, room noise.
- `rig.dart`: one run through the app's path.
- `clap_measure_test.dart`: what is asked and how it is counted.

The report: `docs/research/clap-measure/REPORT.md`.
