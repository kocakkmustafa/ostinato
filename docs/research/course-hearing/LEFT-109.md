# Lesson-data lessons left unchanged (ORD-OSTINATO-109, 2027-01-02)

The study (`TABLE.md`, packages D1 and D2) named 29 guitar lessons and no ear lesson.
None got a line in this order: one would undo a learner's finished mark, and 28 need a
sentence changed. No lesson, test or sentence a person reads was changed.

## A learner's finished mark (1)

`gtr-s1-m01-06` ("One clear sound") needs lesson data only: a line of 12 notes:
the six open strings in mixed order, each one twice. With it the lesson becomes a measured one, and
a learner of release 1.0.2 who had marked it done by their own report sees it as
"repeat with measurement" and no longer counted. `test/o2_142_catalogue_move_test.dart`
holds that nothing marked done is lost, so the lesson stays a self-check. ORD-070 needs
the same care for every lesson it makes measured that 1.0.2 let a learner mark done.

## D1: the text lets the learner choose the line (3)

| Lesson | Sentence that a fixed line would contradict |
|---|---|
| `gtr-s2-m09-02` | "choose 7 note names; find and play each one on strings 6 and 5" |
| `gtr-s2-m09-13` | the learner brings an unseen eight-bar line; "The app does not show one" |
| `gtr-s4-m18-10` | "choose an eight-bar line ... that you have not played or heard" |

## D2: chord shapes plucked string by string (25)

Each task tells the learner to listen to or count the strings themselves (or to
note the ones they do not hear). With a line the app would judge the plucked notes
and not the strums or changes in the same task. The judge is also not measured on
strings that ring into each other; that measurement was not made here.

- `gtr-s1-m04-01`
- `gtr-s1-m04-02`
- `gtr-s1-m04-03`
- `gtr-s1-m04-04`
- `gtr-s1-m04-05`
- `gtr-s1-m04-06`
- `gtr-s2-m05-07`
- `gtr-s2-m07-01`
- `gtr-s2-m07-02`
- `gtr-s2-m07-04`
- `gtr-s2-m07-05`
- `gtr-s2-m07-09`
- `gtr-s3-m10-01`
- `gtr-s3-m10-02`
- `gtr-s3-m10-07`
- `gtr-s3-m14-02`
- `gtr-s3-m14-03`
- `gtr-s4-m15-01`
- `gtr-s4-m15-02`
- `gtr-s4-m15-03`
- `gtr-s4-m15-04`
- `gtr-s4-m15-09`
- `gtr-s4-m16-01`
- `gtr-s4-m16-02`
- `gtr-s4-m16-03`
