# Course measurement

Measures how well the engine recognises notes, note beginnings and rhythm for
ukulele, electric bass, flute and recorder. It only reads the engine.

From a clean clone, in the repository root:

    flutter pub get
    ./tool/fetch_pose_model.sh    # the tests need this app asset
    dart run tools/course_measure/measure.dart                # made-up sound only
    python3 -I tools/course_measure/fetch_tinysol.py /some/dir
    dart run tools/course_measure/measure.dart --data /some/dir \
        --out docs/research/course-measure/numbers.md
    flutter test tools/course_measure/course_measure_test.dart

The first run takes a few minutes, the run with recordings about half an hour.
No audio is committed. The tests are not part of the repository checks; run
them by hand after a change here or in the engine.

- `datasets.json`: licence record, one entry per data set looked at.
- `sounds.dart`: made-up sound and the two paths (`clean`, `phone`).
- `trials.dart`: what is asked and how it is counted.
- `recordings.dart`: reads the fetched recordings.

A new instrument is one entry in `Instrument` in `sounds.dart`.

Judges: `app` is the judge the lessons use (`judgeNote`), unchanged. `opened`
uses the same beginning finder and gives the pitch check the instrument's own
range. It is a question to the engine, not a change of it.

The report: `docs/research/course-measure/REPORT.md`.
