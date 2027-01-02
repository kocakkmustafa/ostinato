# Italian reading (it.json)

Read: all 515 texts against source.json (English and Turkish); terms compared with assets/l10n/it.gtr.json and it.json.
Fixed: 24 texts. `python3 -B check.py`: 515 texts, 12 languages, 0 errors.

## Fixes

- pass.sound: percentages lacked an article; recast as a list so no article depends on the number.
- bass-s0-m01-02.how: "until it shows" said "while it shows"; added "non".
- bass-s0-m01-05.how: "until the notes sound even" had the same fault and repeated "suonare".
- bass-s0-m05-01.how: "Appoggia il battito" was unnatural; now gives the first beat more weight.
- bass-s0-test.part2.title: "smorzati" as a noun replaced by "smorzamento".
- bass-s1-m01-04.how: "al A" to "all'A".
- bass-s1-test.part3.title: said "two feels"; now "two-beat feel", as in bass-s1-m03-05.title.
- bass-s2-m04-05.how: "the count stays" was unclear.
- bass-s3-m03-01.how: "Inizia la fondamentale" was ungrammatical in use.
- bass-s3-m03-04.title: said "notes of seventh"; now notes of the seventh chord.
- bass-s3-m03-05.how: "La Maj7" read as the chord; the sentence means its seventh.
- bass-s3-m05-01.how: "D e E" to "D ed E".
- bass-s3-m05-04.how: "una vicina di semitono" was unnatural.
- bass-s4-m01-06.how: "the shape stays" was unclear.
- bass-s4-m02-03.how: said the beat is near the next root; it is the note on four.
- bass-s4-m02-06.goal: "Fai walking" was unnatural.
- bass-s4-m03-04.how: "notes stay" was unclear.
- bass-s4-m04-03.how: "Appoggia" (rest lightly) for fingers that must press.
- bass-s4-m04-06.how: "before you start" attached to the wrong verb.
- bass-s4-m04-06.pass: agreement error.
- bass-s4-m05-02.goal: "chart" was "schema"; now "sigle", as in the titles.
- bass-s4-m05-02.how: "accordi bemolli" was unnatural.
- bass-s4-m05-03.goal: same "chart" term as above.
- bass-s4-m05-06.how: "a parti di" to "a blocchi di".

## Open

- No native speaker check. Nothing was seen on a screen (length, line breaks).
- bass-s2-m03-01.how counts sixteenths "ti-ri-ti-ri" (English "one e and a", Turkish "ta ka di mi"): a teacher's choice.
- "Feel", "walking", "groove", "fill", "slide" stay in English, as musicians' terms.
- Two titles say "a corda vuota" (bass-s0-m05-03, bass-s1-m04-03); the texts say "a vuoto". Both are correct Italian.
- Faults in the source texts are listed in ../SOURCE-FAULTS.md and were not changed there.

`course.title` was added after this reading.
