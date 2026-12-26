# The whole reading of the voice and piano lessons (O2-095, part B)

Every English voice and piano lesson was read from beginning to end as a learner reads it, not a sample. Confirmed faults were repaired in English and Turkish and then in the 12 other languages.

**All readers, second readers, writers and translators were AI sessions. No outside person, no music teacher and no native speaker took part.**

## What was read

- 400 of 400 lessons (240 voice, 160 piano, level tests included), each once by a fresh reader in teaching order.
- A second reader, who had not found them, judged each finding against the lesson: 289 confirmed, 47 refused.
- The first readers had been told false things about the screens (for example that a piano page shows a staff). So all 400 lessons were read a second time by fresh readers with what each screen really gives, taken from the code. They made 78 more findings and changed or took back 15 of the planned repairs.
- 20 of these new findings were not followed: they concern sentences about a connected keyboard, see "Limits".
- The recurring kinds were then searched through all 400 lessons.
- The writer of the Turkish text read each new English text against the lesson and the code once more: 6 more were corrected.

## What was repaired

- **402 places in 246 lessons.** 245 stand in texts that a screen shows. 157 stand in "common errors", "make it easier" and pass rules that no screen shows today.
- They lead to 348 different text pairs (English with Turkish).

| Part | shown | not shown |
|---|---|---|
| Voice level 1 | 20 | 27 |
| Voice level 2 | 30 | 46 |
| Voice level 3 | 33 | 31 |
| Voice level 4 | 72 | 28 |
| Piano level 1 | 25 | 5 |
| Piano level 2 | 33 | 9 |
| Piano level 3 | 32 | 11 |

Where the repaired texts stand: an explanation 145, a common error 127, the task 56, the own check 35, the easier way 16, the pass rule 15, the goal 8.

The kinds that ran through the courses:
- A piano text sent the learner to a staff or a sign, but the page gives the notes by name.
- A piano own check asked for a comparison "at the slow tempo" where only one tempo can be heard.
- A voice text asked to read the whole line first, but a long line shows only its beginning before singing.
- A voice text spoke of written notes where the screen draws blocks, or of a click where there is none.
- The voice course teaches "half step" and still said "semitone" in its error lines.
- A term was used before it was taught.

Repairs in the data: the sung lines of `voc-s3-m10-03`, `voc-s3-m10-04`, `voc-s3-m11-07` now hold every round that the task asks for, with a rest after each (`test/o2_095_voice_rounds_test.dart`).

One fault in the app: six lessons count their tempo in dotted quarters and say so in the task, but the tempo line of the page printed a plain quarter note. It now prints the dotted quarter (`test/o2_095_dotted_tempo_test.dart`). The sounding tempo and every judgement are unchanged.

## The languages

| Language | new texts in the catalog | of these the earlier wording, kept because it still fits | read by a second reader | corrected | of these in meaning |
|---|---|---|---|---|---|
| tr | 345 | 40 | 345 | 6 | 2 |
| ar | 345 | 38 | 345 | 6 | 3 |
| de | 345 | 38 | 345 | 7 | 1 |
| es-419 | 345 | 40 | 345 | 3 | 2 |
| fr | 345 | 35 | 345 | 8 | 0 |
| hi | 345 | 40 | 345 | 2 | 0 |
| id | 345 | 39 | 345 | 5 | 4 |
| it | 345 | 40 | 345 | 7 | 0 |
| ja | 345 | 41 | 345 | 9 | 5 |
| ko | 345 | 40 | 345 | 6 | 0 |
| pl | 345 | 39 | 345 | 10 | 1 |
| pt-BR | 345 | 40 | 345 | 2 | 1 |
| zh-Hans | 345 | 33 | 345 | 7 | 1 |

The second reader of a language read all changed texts beside the English.

## The last look at the finished change

Two fresh reviewers read the finished change on their own, without the reasons behind it.

- The first looked at the truth of the English and Turkish texts, at safety and at the code. It named four faults in the texts, all four repaired:
  - `voc-s3-m12-09` and `voc-s4-m18-05`: our own repair had narrowed the advice to leave out what is too high. It covers every note and phrase again.
  - `pno-s2-m08-11`: an explanation still named a run that the repaired task no longer has.
  - The level tests of voice 1, 2 and 3 still said "the test ends without a result", although passed parts are kept. Only level 4 had been repaired.
- The second looked at the 12 other languages, the message ids and this record. It found no wrong, softened or missing translation. Numbers, notes and tempos were compared by script in all new texts; 58 to 100 texts per language were also read. It corrected this record: a part of the texts keeps its earlier wording (column in the table above).
- The five texts repaired after that were read once more by a third reader in all 12 languages: four corrections (Hindi one of meaning; Arabic, Spanish and Portuguese wording). They are not in the table above.
- One name was changed after the second reader in Chinese (four texts), so that it is written as in the rest of the course.

**Left open, found by both:** only the tempo line of the lesson page prints the dotted quarter. The practice page, the result, the list of lessons and the path still print a plain quarter note with the right number for the same six lessons. The number and the sound are right; the sign is not.

## Limits, stated honestly

- Two readings find much, not everything.
- Nothing was seen on a device and nothing was heard: the readers had the texts and the lesson data, and the facts about the screens were read from the code.
- Several piano pages say that a connected keyboard lets the app judge the line. The code can do that, but the switch for connected keyboards is off, and so is the piano course. The two switches are separate: if the piano opens before the keyboard, these sentences promise something that is missing. They were left as they are.

## Findings that were not repaired

### Refused by the second reader (47)

| Finding | Lesson | Why it is no fault |
|---|---|---|
| voc01-06 | voc-s1-m01-07 | The text says to swallow or take a sip of water instead of clearing the throat, and only one choice has a sip in it. A learner can answer from the page; the 30-minute rest is tied to a tight throat or pushing, which the situation does not mention. |
| voc01-08 | voc-s1-m01-09 | What to do is clear without knowing the term: replay the reference and aim a little higher. In 1-2-3 a beginner reads "two whole steps above 1" as two steps up, which is right. |
| voc01-13 | voc-s1-m02-04 | The result stands directly above its advice, and the advice is the place to say what a fifth is (see voc01-14). With that repaired, the short result is clear. |
| voc02-01 | voc-s1-m02-05 | The sentence is true in general and does not deny explanation 5. The instruction is the same in both places and clear: judge only the pitch. |
| voc02-02 | voc-s1-m02-06 | The learner does the same either way: get closer on the second try, and a note already within 50 cents is fine. The page does not say that every single note must count, so the proposed text would state a stricter rule nobody has confirmed. |
| voc02-05 | voc-s1-m02-08 | The result directly above says "a little low", so the direction is known. Hearing the note again and humming it first is sound advice for finding it. |
| voc02-07 | voc-s1-m02-10 | The advice fits a home note that sinks over three rounds: refresh do before the last one and compare. The result above already says the last do was lower, so the direction is clear. |
| voc02-10 | voc-s1-m02-11 | The result directly above says "a little low", so the direction is known. Hearing the note again and humming it first is sound advice for finding it. |
| voc02-11 | voc-s1-m02-12 | This only describes the span. The learner hears each note and sings it back, so nothing has to be worked out from "do" and "sol", and the next sentence says in plain words that the notes lie fairly close. |
| voc02-13 | voc-s1-m02-12 | The result directly above says "a little low", so the direction is known. Hearing the note again and humming it first is sound advice for finding it. |
| voc04-01 | voc-s2-m05-01 | The same page says what sounds: "The drone holds do underneath". Explaining 'tonic' belongs in explanation 1, the very next line (see voc04-02), so the goal can stay. |
| voc04-04 | voc-s2-m05-02 | The goal on the same page already tells the learner what to sing without the top do: 1-3-5-3-1. The general sentence about leaving out a note does not contradict it. |
| voc05-06 | voc-s2-m06-08 | The text says only "may have", and its advice (hear the new note, call it do, count again) also repairs a count that stopped a step early. The learner does the right thing either way. |
| voc05-07 | voc-s2-m06-10 | The same sentence says what is meant: keep your air steady as you go down. Self check 3 adds "without pressing down", so 'support' does not send the learner astray. |
| voc05-08 | voc-s2-m06-13 | "Two of each" is right, and "up and down" describes the ten as a mix, as the goal does. Both major thirds do go down (mi-do, la-fa), but the task lists every interval, so nobody sings anything false. |
| voc05-11 | voc-s2-m07-03 | The dotted quarter is 1.5 beats and ends on the 'and'. The line just before says exactly that: sing on 1, hold through 2, sing again on the "and" of 2. In this place 'through beat 2' is clear. |
| voc05-12 | voc-s2-m07-03 | The dotted quarter is 1.5 beats and ends on the 'and'. The same sentence puts the eighth on the 'and', and explanations 1 and 3 give the length and the count, so the learner cannot make a half note of it. |
| voc05-13 | voc-s2-m07-03 | The dotted quarter is 1.5 beats and ends on the 'and'. Explanation 3 uses 'through' in this sense, and the next self check places the eighth on the 'and', so the check can be ticked without doubt. |
| voc05-14 | voc-s2-m07-03 | The dotted quarter is 1.5 beats and ends on the 'and'. The sentence itself goes on "sing the eighth on the 'and' after it", so the end of the long note is given. |
| voc05-15 | voc-s2-m07-03 | 'Ta' is named as the spoken part, and nobody can say two things at once, so the counting can only be silent. The learner has nothing to guess. |
| voc06-02 | voc-s2-m07-06 | 'Ta' is named as the spoken part, and nobody can say two things at once, so the counting can only be silent. |
| voc06-04 | voc-s2-m07-09 | Speaking in rhythm on one note is how the course says it since level 1 (voc-s1-m04-04, voc-s1-m04-06). Whether the learner speaks or chants on one pitch, the exercise does its work. |
| voc06-14 | voc-s2-m08-06 | The text already divides the line into its four phrases, and phrase ends are the breath places. The lengths (two beats for mi, mi, fa and four for do) are in the notes the learner sees. |
| voc08-08 | voc-s2-test | The piece is sung to an accompaniment with a click (production note of the test), so the tempo is heard and need not be guessed. 'The tempo of its lesson' is not supported by anything on the page. |
| voc13-04 | voc-s4-m15-08 | Explanation 2 says each round starts on "mm" and then opens to "mah", so there is one opening per round, and the reference sings the pattern as a model. The exact moment of opening does not change the notes or the result. |
| voc14-01 | voc-s4-m16-01 | The five notes come back in lessons 2, 7, 9, 12 and the checkpoint, so they are spread through the whole module. Lesson 3 clearly introduces the minor pentatonic as another scale; nobody learns anything false here. |
| voc14-08 | voc-s4-m16-10 | Explanation 2 already says that the chords are heard in the head. The learner can answer this check honestly, whether from the sample or from inner hearing; once explanation 3 is repaired nothing is open. |
| voc14-11 | voc-s4-m16-13 | The cure is to count the four I bars, and that is stated first. Listening for IV, in the sample or in the head as the lesson on the form taught, only supports the count; nothing suggests that the learner should stop counting. |
| voc15-05 | voc-s4-m17-03 | The sentence plainly means the turn twice at the same slow speed. The lesson has no set tempo, and either reading is good practice. |
| pno19-01 | pno-s1-m01-04 | The order in the text is choose, name, play: the learner says for example "F3" and then plays F3. The task can be done, and self check 3 (each named note in the right octave) fits it. |
| pno19-06 | pno-s1-m01-08 | Each checklist item names what to repeat. A learner who did not tick "I released each key" will play C4 to G4 again; the loose use of "routine" does not stop anyone. |
| pno20-01 | pno-s1-m02-09 | The instruction (hold two beats) is complete without the word, and "phrase" is close to its everyday meaning. The easier version shows its size: bars 1–2 and bars 3–4 are the two phrases. |
| pno20-04 | pno-s1-m03-02 | The result is right (space 2 is C in the bass clef and A in the treble clef, two steps lower by letter), and the advice to start from F3 works without knowing the other clef. The place to introduce the treble clef is explanation 5 (pno20-03); once that is repaired, this text needs no second gloss. |
| pno21-01 | pno-s1-m04-02 | This is a preview: the line has no eighths and the text says they are played later in the module. Nothing here depends on the sign; the place to explain it is m04-06 (pno21-04). |
| pno22-10 | pno-s2-m06-01 | The run is 14 quarters and a half note (14 + 2 = 16 beats). The learner sees that half note in the line, has read half notes since level 1 and plays with a click; 'one note per beat' names the general pace, as in the other scale lessons. |
| pno23-06 | pno-s2-m06-07 | The term is explained fully only in m09-09, but the same sentence says at once what is meant: 'the same white keys, starting on A'. The learner can play from that without stopping, and the statement is true. |
| pno23-09 | pno-s2-m06-11 | Fingers 1, 2 and 3 do play two keys each in a one-octave scale, but whether the app marks a place, asks only for single keys or accepts both cannot be seen from the pack. The text gives a true picture of the question type; a repair would have to guess. The app's behaviour should be checked separately. |
| pno23-10 | pno-s2-m06-11 | The heading of this error is 'the thumb was chosen for B♭ in F major', so the cure speaks of F major, names the hand and is true: right-hand finger 4 plays B♭. The left-hand map stands in explanation 1. |
| pno24-03 | pno-s2-m07-07 | The term is new, but it stands in a row with first and second inversion, both just taught by their bottom note, and the next line shows it as C4 E4 G4. The learner knows what to play and does not have to guess. |
| pno26-01 | pno-s2-m09-06 | The wording is short, but it says the note was read as if in the other clef, and the remedy names the fix exactly: down from C4 below the treble staff, up from C4 above the bass staff, check the clef first. The learner knows what to do. |
| pno26-02 | pno-s2-m09-09 | Explanation 2 just above says what the key signature is, the task calls it "one flat in the key signature", and s2-m06-05 taught "F major has one flat: B♭". Whether the learner says "one flat", "B flat" or "F major", the step does its job. |
| pno27-01 | pno-s3-m10-08 | The last note is a whole note on beat 1 of bar 7 and the empty bar is bar 8. The empty bar is a whole bar between bar lines, the line and the reference show where it starts, and the course uses the same words for every scale. "One note per beat" describes the run, and a learner counting in fours with the click stays in place. |
| pno27-02 | pno-s3-m10-10 | 14 quarters and a last note on beat 3 of bar 4: 14 + 2 = 16 beats. The empty bar starts at the next bar line, which the line and the reference show, and the course has used the same words for one-octave scales since Level 2. The learner has met this ending many times. |
| pno28-03 | pno-s3-m12-02 | The goal only sums up: one C4 on each of the 16 beats. Explanations 2 to 4 and the task say exactly when finger and pedal come up, so nobody would hold the note for the full beat. |
| pno28-04 | pno-s3-m12-02 | The sentence gives the general reason why the microphone does not judge pedalled lines, and it is the same in every pedal lesson. What to do and when the sound stops is stated clearly in the texts below, so the learner does nothing differently because of it. |
| pno28-08 | pno-s3-m12-05 | The next sentence gives the condition: neighbouring notes held together blur. The task also says "with the pedal held". As a first rule for scale steps it is right and does not deny the pedal change on each note from two lessons before. |
| pno28-09 | pno-s3-m13-02 | The last note lasts a full second at ♩=60 and no legato is asked for. Moving within that beat is the normal way to reach the new root in time, and other lessons of the level say it the same way (pno-s3-m11-03: "Move the hand during the half note"). |

### Confirmed first, then refuted by the code of the app (10)

| Finding | Why |
|---|---|
| voc16-12 | The tempo 50 of `voc-s4-m18-11` counts dotted quarters and is right. |
| voc14-09 | It asked for better timing. In a sung melody the app judges the pitch only, never the timing. |
| voc03-14 | The melody can be heard before singing, and no chords sound. The old text is true. |
| pno25-08 | The app shows and judges the line of the two hands. The other line, with keys together, never reaches the microphone. |
| pno30-06 | The same as pno25-08. |
| pno28-01 | The app counts bars from beats, so a stored section may hold two bars. The page has its 16 bars. |
| pno21-02 | The page draws the silence as one rest, however it is stored. Nothing would change for the learner. |
| voc09-07 | The app fills a round up to a whole bar, so the rest between the rounds is there. |
| voc09-08 | The same as voc09-07. |
| voc11-01 | A rest after the last note changes nothing that is heard, shown or judged. |

## Every repaired place

The texts themselves are in the commits of this branch.

- `pno-s1-m01-03`: practice.task
- `pno-s1-m01-05`: selfCheck.2
- `pno-s1-m01-06`: commonErrors.2.error, commonErrors.2.fix
- `pno-s1-m01-07`: commonErrors.1.error
- `pno-s1-m02-01`: practice.task, selfCheck.1
- `pno-s1-m02-02`: explanation.1
- `pno-s1-m02-05`: goal
- `pno-s1-m02-09`: selfCheck.2
- `pno-s1-m03-02`: explanation.2, explanation.4, goal, practice.task
- `pno-s1-m03-03`: explanation.0, explanation.1
- `pno-s1-m03-04`: commonErrors.1.fix
- `pno-s1-m03-05`: explanation.3, practice.task
- `pno-s1-m03-06`: explanation.1
- `pno-s1-m03-09`: explanation.2
- `pno-s1-m04-02`: explanation.4
- `pno-s1-m04-05`: explanation.3
- `pno-s1-m04-06`: explanation.0
- `pno-s1-m04-07`: explanation.1
- `pno-s1-m04-08`: explanation.2
- `pno-s1-m04-10`: practice.task, selfCheck.2
- `pno-s1-test`: adaptation, practice.pass.text
- `pno-s2-m05-01`: explanation.2, explanation.3, explanation.4
- `pno-s2-m05-07`: adaptation, commonErrors.1.fix
- `pno-s2-m05-08`: adaptation
- `pno-s2-m05-09`: explanation.3
- `pno-s2-m05-10`: commonErrors.1.fix, selfCheck.0
- `pno-s2-m06-01`: explanation.5
- `pno-s2-m06-03`: commonErrors.0.fix, explanation.0, explanation.4
- `pno-s2-m06-04`: explanation.3
- `pno-s2-m06-05`: commonErrors.0.fix
- `pno-s2-m06-09`: explanation.2, explanation.3
- `pno-s2-m06-10`: commonErrors.1.fix
- `pno-s2-m07-05`: explanation.2
- `pno-s2-m07-06`: explanation.1
- `pno-s2-m07-08`: explanation.0, explanation.2
- `pno-s2-m07-10`: commonErrors.0.fix
- `pno-s2-m08-01`: explanation.0
- `pno-s2-m08-02`: explanation.1, selfCheck.1
- `pno-s2-m08-05`: selfCheck.3
- `pno-s2-m08-09`: explanation.2, explanation.3
- `pno-s2-m08-10`: explanation.1
- `pno-s2-m08-11`: commonErrors.0.fix, explanation.1, explanation.3, practice.task
- `pno-s2-m08-12`: explanation.1, selfCheck.3
- `pno-s2-m08-13`: explanation.1
- `pno-s2-m09-01`: goal, practice.task
- `pno-s2-m09-02`: practice.task, selfCheck.2
- `pno-s2-m09-11`: explanation.4
- `pno-s3-m10-04`: commonErrors.0.fix
- `pno-s3-m10-10`: practice.task
- `pno-s3-m11-01`: commonErrors.0.fix
- `pno-s3-m11-02`: selfCheck.2
- `pno-s3-m11-03`: selfCheck.0
- `pno-s3-m11-07`: explanation.3, selfCheck.1
- `pno-s3-m11-09`: selfCheck.3
- `pno-s3-m11-11`: explanation.2
- `pno-s3-m11-12`: commonErrors.1.fix
- `pno-s3-m12-02`: commonErrors.1.fix
- `pno-s3-m12-03`: explanation.4
- `pno-s3-m12-04`: commonErrors.1.fix
- `pno-s3-m12-05`: goal
- `pno-s3-m13-02`: commonErrors.1.fix
- `pno-s3-m13-03`: commonErrors.1.fix
- `pno-s3-m13-05`: commonErrors.0.fix
- `pno-s3-m13-10`: explanation.2
- `pno-s3-m13-12`: explanation.4
- `pno-s3-m14-03`: selfCheck.3
- `pno-s3-m14-04`: commonErrors.1.fix, explanation.4, selfCheck.3
- `pno-s3-m14-05`: explanation.2, selfCheck.3
- `pno-s3-m14-06`: adaptation
- `pno-s3-m14-07`: explanation.2, selfCheck.3
- `pno-s3-m14-08`: explanation.2, selfCheck.2
- `pno-s3-m14-09`: explanation.1, selfCheck.3
- `pno-s3-m14-10`: explanation.3, selfCheck.3
- `pno-s3-m14-11`: selfCheck.3
- `pno-s3-m14-13`: explanation.3, selfCheck.3
- `pno-s3-m14-15`: explanation.0, explanation.3, practice.task
- `pno-s3-m14-16`: explanation.1, explanation.3
- `pno-s3-test`: adaptation
- `voc-s1-m01-02`: commonErrors.1.fix, practice.pass.text
- `voc-s1-m01-05`: explanation.3
- `voc-s1-m01-06`: adaptation, goal
- `voc-s1-m01-09`: practice.pass.text
- `voc-s1-m02-03`: explanation.1, explanation.3, practice.pass.text
- `voc-s1-m02-04`: commonErrors.0.fix, explanation.1
- `voc-s1-m02-07`: commonErrors.1.fix
- `voc-s1-m02-08`: explanation.4, practice.pass.text
- `voc-s1-m02-10`: adaptation, explanation.1
- `voc-s1-m02-11`: practice.pass.text
- `voc-s1-m02-12`: commonErrors.1.fix, explanation.2, practice.pass.text
- `voc-s1-m03-01`: commonErrors.0.error, explanation.2
- `voc-s1-m03-02`: selfCheck.0
- `voc-s1-m03-03`: commonErrors.0.error, commonErrors.0.fix
- `voc-s1-m03-04`: commonErrors.0.error, commonErrors.1.error, practice.task
- `voc-s1-m03-05`: commonErrors.2.error
- `voc-s1-m03-06`: commonErrors.0.error
- `voc-s1-m03-07`: commonErrors.1.error, explanation.4
- `voc-s1-m03-08`: explanation.1
- `voc-s1-m03-09`: commonErrors.0.fix, practice.pass.text
- `voc-s1-m03-10`: commonErrors.0.error
- `voc-s1-m04-01`: explanation.1
- `voc-s1-m04-02`: commonErrors.1.error, explanation.0
- `voc-s1-m04-03`: explanation.1
- `voc-s1-m04-04`: commonErrors.1.fix, selfCheck.1
- `voc-s1-m04-06`: commonErrors.1.fix, goal
- `voc-s1-m04-08`: explanation.0
- `voc-s1-test`: adaptation, explanation.4
- `voc-s2-m05-01`: commonErrors.0.error, commonErrors.0.fix, explanation.0, explanation.1
- `voc-s2-m05-02`: commonErrors.0.error, practice.task
- `voc-s2-m05-03`: commonErrors.0.error, commonErrors.1.error, explanation.2, explanation.4
- `voc-s2-m05-04`: adaptation, commonErrors.0.error, commonErrors.0.fix, explanation.1, goal, practice.task
- `voc-s2-m05-07`: commonErrors.1.error, practice.task
- `voc-s2-m05-08`: commonErrors.0.error
- `voc-s2-m05-09`: commonErrors.1.error
- `voc-s2-m05-10`: commonErrors.0.error
- `voc-s2-m06-01`: explanation.4, practice.task
- `voc-s2-m06-02`: commonErrors.0.error, commonErrors.1.error
- `voc-s2-m06-03`: commonErrors.0.error, commonErrors.0.fix, commonErrors.1.error, explanation.3
- `voc-s2-m06-04`: commonErrors.0.fix, explanation.4, practice.task
- `voc-s2-m06-05`: commonErrors.0.fix, commonErrors.1.error
- `voc-s2-m06-06`: commonErrors.0.error
- `voc-s2-m06-07`: explanation.4
- `voc-s2-m06-09`: commonErrors.0.error
- `voc-s2-m06-10`: commonErrors.0.error
- `voc-s2-m06-11`: commonErrors.0.error, commonErrors.1.error
- `voc-s2-m06-12`: commonErrors.0.error
- `voc-s2-m06-13`: commonErrors.0.error, commonErrors.1.error, explanation.4
- `voc-s2-m07-03`: explanation.1
- `voc-s2-m07-06`: commonErrors.0.fix
- `voc-s2-m07-07`: commonErrors.2.fix
- `voc-s2-m08-02`: commonErrors.0.error, commonErrors.2.fix
- `voc-s2-m08-03`: adaptation, selfCheck.2
- `voc-s2-m08-04`: commonErrors.0.error, commonErrors.1.error, commonErrors.1.fix
- `voc-s2-m08-05`: explanation.0
- `voc-s2-m08-06`: commonErrors.2.error, practice.task
- `voc-s2-m08-09`: practice.task
- `voc-s2-m09-02`: explanation.3, explanation.4
- `voc-s2-m09-03`: explanation.3, explanation.4
- `voc-s2-m09-05`: commonErrors.1.error
- `voc-s2-m09-06`: commonErrors.0.error
- `voc-s2-m09-07`: commonErrors.1.fix
- `voc-s2-m09-08`: commonErrors.0.fix
- `voc-s2-m09-10`: adaptation
- `voc-s2-m09-11`: explanation.1
- `voc-s2-m09-12`: practice.task
- `voc-s2-m09-13`: commonErrors.0.fix, commonErrors.1.fix, explanation.0
- `voc-s2-m09-15`: commonErrors.1.fix
- `voc-s2-test`: adaptation, explanation.4, practice.task
- `voc-s3-m10-02`: explanation.0
- `voc-s3-m10-03`: explanation.0
- `voc-s3-m10-07`: explanation.0
- `voc-s3-m10-11`: explanation.4
- `voc-s3-m10-12`: practice.task
- `voc-s3-m11-01`: explanation.4
- `voc-s3-m11-02`: adaptation, practice.pass.text
- `voc-s3-m11-03`: practice.pass.text
- `voc-s3-m11-04`: commonErrors.1.fix, selfCheck.2
- `voc-s3-m11-07`: commonErrors.1.fix
- `voc-s3-m11-08`: selfCheck.1
- `voc-s3-m11-09`: selfCheck.1
- `voc-s3-m11-10`: practice.pass.text, practice.task
- `voc-s3-m12-01`: commonErrors.0.error, commonErrors.1.error
- `voc-s3-m12-02`: commonErrors.0.error, explanation.4
- `voc-s3-m12-04`: commonErrors.0.error, commonErrors.1.error
- `voc-s3-m12-05`: commonErrors.0.error, commonErrors.0.fix
- `voc-s3-m12-06`: commonErrors.0.error, commonErrors.0.fix
- `voc-s3-m12-07`: commonErrors.0.error, commonErrors.1.error, practice.task
- `voc-s3-m12-08`: commonErrors.0.error
- `voc-s3-m12-09`: commonErrors.0.error, commonErrors.0.fix, explanation.1, explanation.4
- `voc-s3-m12-10`: commonErrors.0.error, commonErrors.0.fix, explanation.1, explanation.4
- `voc-s3-m12-11`: commonErrors.0.error
- `voc-s3-m12-12`: commonErrors.0.error, commonErrors.1.error, explanation.2
- `voc-s3-m13-01`: explanation.1
- `voc-s3-m13-02`: commonErrors.1.fix, explanation.2
- `voc-s3-m13-04`: commonErrors.0.fix, explanation.0
- `voc-s3-m13-07`: practice.task
- `voc-s3-m13-09`: practice.task
- `voc-s3-m13-10`: explanation.1
- `voc-s3-m13-11`: practice.task
- `voc-s3-m14-02`: explanation.1
- `voc-s3-m14-04`: commonErrors.1.fix
- `voc-s3-m14-07`: practice.pass.text
- `voc-s3-m14-08`: explanation.1, practice.task
- `voc-s3-m14-09`: commonErrors.1.fix, explanation.1, explanation.3, practice.task
- `voc-s3-m14-12`: explanation.3, explanation.5
- `voc-s3-test`: adaptation, explanation.4
- `voc-s4-m15-02`: commonErrors.1.error, explanation.2, practice.pass.text
- `voc-s4-m15-03`: commonErrors.0.error
- `voc-s4-m15-04`: commonErrors.2.error
- `voc-s4-m15-05`: commonErrors.1.error
- `voc-s4-m15-06`: commonErrors.2.error
- `voc-s4-m15-08`: explanation.2
- `voc-s4-m15-09`: explanation.3, explanation.4
- `voc-s4-m15-10`: commonErrors.0.error
- `voc-s4-m15-11`: practice.task
- `voc-s4-m15-13`: explanation.0, practice.task, selfCheck.4
- `voc-s4-m16-02`: selfCheck.0
- `voc-s4-m16-03`: commonErrors.0.error, commonErrors.1.error, explanation.2
- `voc-s4-m16-04`: commonErrors.0.error, selfCheck.0
- `voc-s4-m16-05`: commonErrors.0.error, commonErrors.1.error
- `voc-s4-m16-07`: practice.task
- `voc-s4-m16-08`: adaptation, practice.task
- `voc-s4-m16-09`: explanation.1, explanation.4
- `voc-s4-m16-10`: commonErrors.1.error, explanation.2
- `voc-s4-m16-11`: commonErrors.0.error, explanation.4
- `voc-s4-m16-13`: commonErrors.0.fix, practice.task
- `voc-s4-m16-14`: commonErrors.0.error, explanation.3
- `voc-s4-m17-01`: explanation.0, explanation.3
- `voc-s4-m17-02`: commonErrors.1.fix, practice.task
- `voc-s4-m17-03`: explanation.0
- `voc-s4-m17-06`: explanation.0
- `voc-s4-m17-07`: commonErrors.1.fix
- `voc-s4-m17-08`: practice.pass.text
- `voc-s4-m17-09`: practice.task
- `voc-s4-m17-11`: explanation.1, explanation.2, practice.task
- `voc-s4-m17-12`: explanation.1, explanation.3, practice.task
- `voc-s4-m17-13`: commonErrors.0.fix
- `voc-s4-m17-14`: practice.pass.text
- `voc-s4-m18-01`: practice.task
- `voc-s4-m18-02`: practice.task
- `voc-s4-m18-03`: explanation.4, practice.task
- `voc-s4-m18-05`: adaptation, explanation.4
- `voc-s4-m18-06`: explanation.1
- `voc-s4-m18-10`: practice.task
- `voc-s4-m18-11`: practice.task
- `voc-s4-m18-12`: practice.task
- `voc-s4-m18-13`: commonErrors.0.error, explanation.1, explanation.3, practice.task
- `voc-s4-m18-14`: practice.task
- `voc-s4-m18-15`: practice.task
- `voc-s4-m18-16`: practice.task
- `voc-s4-m19-01`: practice.task
- `voc-s4-m19-03`: goal, practice.task
- `voc-s4-m19-06`: explanation.3, practice.task
- `voc-s4-m19-07`: explanation.2, explanation.3, selfCheck.1
- `voc-s4-m19-08`: commonErrors.1.fix, explanation.1
- `voc-s4-m19-09`: explanation.2, explanation.3
- `voc-s4-m19-10`: practice.task
- `voc-s4-m19-11`: practice.task
- `voc-s4-m19-12`: explanation.1, practice.task
- `voc-s4-m19-13`: commonErrors.1.fix, explanation.0, practice.task
- `voc-s4-m19-14`: explanation.2, practice.task
- `voc-s4-m19-15`: commonErrors.0.error
- `voc-s4-m19-16`: explanation.1, selfCheck.0
- `voc-s4-m19-17`: commonErrors.0.error, explanation.3, selfCheck.1
- `voc-s4-m19-18`: practice.task
- `voc-s4-m19-20`: selfCheck.2
- `voc-s4-test`: explanation.5

## Every lesson read

voc-s1-m01-01, voc-s1-m01-02, voc-s1-m01-03, voc-s1-m01-04, voc-s1-m01-05, voc-s1-m01-06, voc-s1-m01-07, voc-s1-m01-08, voc-s1-m01-09, voc-s1-m02-01, voc-s1-m02-02, voc-s1-m02-03, voc-s1-m02-04, voc-s1-m02-05, voc-s1-m02-06, voc-s1-m02-07, voc-s1-m02-08, voc-s1-m02-09, voc-s1-m02-10, voc-s1-m02-11, voc-s1-m02-12, voc-s1-m03-01, voc-s1-m03-02, voc-s1-m03-03, voc-s1-m03-04, voc-s1-m03-05, voc-s1-m03-06, voc-s1-m03-07, voc-s1-m03-08, voc-s1-m03-09, voc-s1-m03-10, voc-s1-m04-01, voc-s1-m04-02, voc-s1-m04-03, voc-s1-m04-04, voc-s1-m04-05, voc-s1-m04-06, voc-s1-m04-07, voc-s1-m04-08, voc-s1-test, voc-s2-m05-01, voc-s2-m05-02, voc-s2-m05-03, voc-s2-m05-04, voc-s2-m05-05, voc-s2-m05-06, voc-s2-m05-07, voc-s2-m05-08, voc-s2-m05-09, voc-s2-m05-10, voc-s2-m06-01, voc-s2-m06-02, voc-s2-m06-03, voc-s2-m06-04, voc-s2-m06-05, voc-s2-m06-06, voc-s2-m06-07, voc-s2-m06-08, voc-s2-m06-09, voc-s2-m06-10, voc-s2-m06-11, voc-s2-m06-12, voc-s2-m06-13, voc-s2-m07-01, voc-s2-m07-02, voc-s2-m07-03, voc-s2-m07-04, voc-s2-m07-05, voc-s2-m07-06, voc-s2-m07-07, voc-s2-m07-08, voc-s2-m07-09, voc-s2-m07-10, voc-s2-m07-11, voc-s2-m08-01, voc-s2-m08-02, voc-s2-m08-03, voc-s2-m08-04, voc-s2-m08-05, voc-s2-m08-06, voc-s2-m08-07, voc-s2-m08-08, voc-s2-m08-09, voc-s2-m08-10, voc-s2-m09-01, voc-s2-m09-02, voc-s2-m09-03, voc-s2-m09-04, voc-s2-m09-05, voc-s2-m09-06, voc-s2-m09-07, voc-s2-m09-08, voc-s2-m09-09, voc-s2-m09-10, voc-s2-m09-11, voc-s2-m09-12, voc-s2-m09-13, voc-s2-m09-14, voc-s2-m09-15, voc-s2-test, voc-s3-m10-01, voc-s3-m10-02, voc-s3-m10-03, voc-s3-m10-04, voc-s3-m10-05, voc-s3-m10-06, voc-s3-m10-07, voc-s3-m10-08, voc-s3-m10-09, voc-s3-m10-10, voc-s3-m10-11, voc-s3-m10-12, voc-s3-m11-01, voc-s3-m11-02, voc-s3-m11-03, voc-s3-m11-04, voc-s3-m11-05, voc-s3-m11-06, voc-s3-m11-07, voc-s3-m11-08, voc-s3-m11-09, voc-s3-m11-10, voc-s3-m11-11, voc-s3-m11-12, voc-s3-m12-01, voc-s3-m12-02, voc-s3-m12-03, voc-s3-m12-04, voc-s3-m12-05, voc-s3-m12-06, voc-s3-m12-07, voc-s3-m12-08, voc-s3-m12-09, voc-s3-m12-10, voc-s3-m12-11, voc-s3-m12-12, voc-s3-m13-01, voc-s3-m13-02, voc-s3-m13-03, voc-s3-m13-04, voc-s3-m13-05, voc-s3-m13-06, voc-s3-m13-07, voc-s3-m13-08, voc-s3-m13-09, voc-s3-m13-10, voc-s3-m13-11, voc-s3-m14-01, voc-s3-m14-02, voc-s3-m14-03, voc-s3-m14-04, voc-s3-m14-05, voc-s3-m14-06, voc-s3-m14-07, voc-s3-m14-08, voc-s3-m14-09, voc-s3-m14-10, voc-s3-m14-11, voc-s3-m14-12, voc-s3-test, voc-s4-m15-01, voc-s4-m15-02, voc-s4-m15-03, voc-s4-m15-04, voc-s4-m15-05, voc-s4-m15-06, voc-s4-m15-07, voc-s4-m15-08, voc-s4-m15-09, voc-s4-m15-10, voc-s4-m15-11, voc-s4-m15-12, voc-s4-m15-13, voc-s4-m15-14, voc-s4-m16-01, voc-s4-m16-02, voc-s4-m16-03, voc-s4-m16-04, voc-s4-m16-05, voc-s4-m16-06, voc-s4-m16-07, voc-s4-m16-08, voc-s4-m16-09, voc-s4-m16-10, voc-s4-m16-11, voc-s4-m16-12, voc-s4-m16-13, voc-s4-m16-14, voc-s4-m17-01, voc-s4-m17-02, voc-s4-m17-03, voc-s4-m17-04, voc-s4-m17-05, voc-s4-m17-06, voc-s4-m17-07, voc-s4-m17-08, voc-s4-m17-09, voc-s4-m17-10, voc-s4-m17-11, voc-s4-m17-12, voc-s4-m17-13, voc-s4-m17-14, voc-s4-m18-01, voc-s4-m18-02, voc-s4-m18-03, voc-s4-m18-04, voc-s4-m18-05, voc-s4-m18-06, voc-s4-m18-07, voc-s4-m18-08, voc-s4-m18-09, voc-s4-m18-10, voc-s4-m18-11, voc-s4-m18-12, voc-s4-m18-13, voc-s4-m18-14, voc-s4-m18-15, voc-s4-m18-16, voc-s4-m19-01, voc-s4-m19-02, voc-s4-m19-03, voc-s4-m19-04, voc-s4-m19-05, voc-s4-m19-06, voc-s4-m19-07, voc-s4-m19-08, voc-s4-m19-09, voc-s4-m19-10, voc-s4-m19-11, voc-s4-m19-12, voc-s4-m19-13, voc-s4-m19-14, voc-s4-m19-15, voc-s4-m19-16, voc-s4-m19-17, voc-s4-m19-18, voc-s4-m19-19, voc-s4-m19-20, voc-s4-m19-21, voc-s4-test, pno-s1-m01-01, pno-s1-m01-02, pno-s1-m01-03, pno-s1-m01-04, pno-s1-m01-05, pno-s1-m01-06, pno-s1-m01-07, pno-s1-m01-08, pno-s1-m02-01, pno-s1-m02-02, pno-s1-m02-03, pno-s1-m02-04, pno-s1-m02-05, pno-s1-m02-06, pno-s1-m02-07, pno-s1-m02-08, pno-s1-m02-09, pno-s1-m02-10, pno-s1-m03-01, pno-s1-m03-02, pno-s1-m03-03, pno-s1-m03-04, pno-s1-m03-05, pno-s1-m03-06, pno-s1-m03-07, pno-s1-m03-08, pno-s1-m03-09, pno-s1-m03-10, pno-s1-m04-01, pno-s1-m04-02, pno-s1-m04-03, pno-s1-m04-04, pno-s1-m04-05, pno-s1-m04-06, pno-s1-m04-07, pno-s1-m04-08, pno-s1-m04-09, pno-s1-m04-10, pno-s1-m04-11, pno-s1-test, pno-s2-m05-01, pno-s2-m05-02, pno-s2-m05-03, pno-s2-m05-04, pno-s2-m05-05, pno-s2-m05-06, pno-s2-m05-07, pno-s2-m05-08, pno-s2-m05-09, pno-s2-m05-10, pno-s2-m05-11, pno-s2-m05-12, pno-s2-m06-01, pno-s2-m06-02, pno-s2-m06-03, pno-s2-m06-04, pno-s2-m06-05, pno-s2-m06-06, pno-s2-m06-07, pno-s2-m06-08, pno-s2-m06-09, pno-s2-m06-10, pno-s2-m06-11, pno-s2-m06-12, pno-s2-m07-01, pno-s2-m07-02, pno-s2-m07-03, pno-s2-m07-04, pno-s2-m07-05, pno-s2-m07-06, pno-s2-m07-07, pno-s2-m07-08, pno-s2-m07-09, pno-s2-m07-10, pno-s2-m07-11, pno-s2-m08-01, pno-s2-m08-02, pno-s2-m08-03, pno-s2-m08-04, pno-s2-m08-05, pno-s2-m08-06, pno-s2-m08-07, pno-s2-m08-08, pno-s2-m08-09, pno-s2-m08-10, pno-s2-m08-11, pno-s2-m08-12, pno-s2-m08-13, pno-s2-m09-01, pno-s2-m09-02, pno-s2-m09-03, pno-s2-m09-04, pno-s2-m09-05, pno-s2-m09-06, pno-s2-m09-07, pno-s2-m09-08, pno-s2-m09-09, pno-s2-m09-10, pno-s2-m09-11, pno-s2-test, pno-s3-m10-01, pno-s3-m10-02, pno-s3-m10-03, pno-s3-m10-04, pno-s3-m10-05, pno-s3-m10-06, pno-s3-m10-07, pno-s3-m10-08, pno-s3-m10-09, pno-s3-m10-10, pno-s3-m10-11, pno-s3-m10-12, pno-s3-m11-01, pno-s3-m11-02, pno-s3-m11-03, pno-s3-m11-04, pno-s3-m11-05, pno-s3-m11-06, pno-s3-m11-07, pno-s3-m11-08, pno-s3-m11-09, pno-s3-m11-10, pno-s3-m11-11, pno-s3-m11-12, pno-s3-m12-01, pno-s3-m12-02, pno-s3-m12-03, pno-s3-m12-04, pno-s3-m12-05, pno-s3-m12-06, pno-s3-m12-07, pno-s3-m13-01, pno-s3-m13-02, pno-s3-m13-03, pno-s3-m13-04, pno-s3-m13-05, pno-s3-m13-06, pno-s3-m13-07, pno-s3-m13-08, pno-s3-m13-09, pno-s3-m13-10, pno-s3-m13-11, pno-s3-m13-12, pno-s3-m14-01, pno-s3-m14-02, pno-s3-m14-03, pno-s3-m14-04, pno-s3-m14-05, pno-s3-m14-06, pno-s3-m14-07, pno-s3-m14-08, pno-s3-m14-09, pno-s3-m14-10, pno-s3-m14-11, pno-s3-m14-12, pno-s3-m14-13, pno-s3-m14-14, pno-s3-m14-15, pno-s3-m14-16, pno-s3-test
