# One confirming read of the lessons (O2-095)

Written 2026-12-26 by Claude (acc4). Every reader was one of our own fresh reading sessions that had written, searched and repaired none of these texts. **No outside person and no native speaker took part, and none is claimed.** The read stands beside `2026-12-25-language-sample-round-3.md`; it is **not** a fourth draw against the limits of the samples, and it has no limit of its own.

## How it was done

- The rule was fixed before anyone looked: 14 languages, and in each the five lesson ids with the smallest `sha256("<sha>|<language tag>|<lesson id>")`, sha = app main `253f0531f76d860c9318e79b1163ef23b8b02d10`.
- Fresh readers read each lesson whole and sorted what they found into wrong, unclear and taste. A second fresh reader saw every "wrong" and "unclear" and confirmed or rejected it. "Taste" was not checked and is not counted as a fault.
- Only after that the record of the search was opened.

## Result, as it is

| Language | Lessons | wrong | unclear | taste | checked | confirmed | of these wrong | unclear | rejected |
|---|---|---|---|---|---|---|---|---|---|
| ar | 5 | 0 | 5 | 3 | 5 | 5 | 0 | 5 | 0 |
| de | 5 | 0 | 13 | 9 | 13 | 10 | 0 | 10 | 3 |
| en | 5 | 0 | 6 | 5 | 6 | 2 | 0 | 2 | 4 |
| es-419 | 5 | 3 | 8 | 7 | 11 | 8 | 3 | 5 | 3 |
| fr | 5 | 0 | 5 | 7 | 5 | 3 | 0 | 3 | 2 |
| hi | 5 | 0 | 11 | 9 | 11 | 8 | 0 | 8 | 3 |
| id | 5 | 1 | 10 | 5 | 11 | 7 | 1 | 6 | 4 |
| it | 5 | 0 | 5 | 6 | 5 | 3 | 0 | 3 | 2 |
| ja | 5 | 0 | 1 | 7 | 1 | 1 | 0 | 1 | 0 |
| ko | 5 | 0 | 8 | 8 | 8 | 6 | 1 | 5 | 2 |
| pl | 5 | 2 | 9 | 6 | 11 | 8 | 3 | 5 | 3 |
| pt-BR | 5 | 1 | 12 | 7 | 13 | 10 | 1 | 9 | 3 |
| tr | 5 | 0 | 16 | 16 | 16 | 15 | 1 | 14 | 1 |
| zh-Hans | 5 | 0 | 3 | 5 | 3 | 2 | 1 | 1 | 1 |
| total | 70 | 7 | 112 | 100 | 119 | 88 | 11 | 77 | 31 |

"wrong", "unclear" and "taste" are what the first reader said; "of these wrong / unclear" is the class the second reader gave. The 88 confirmed findings stand on 75 different texts: some texts have two faults, and some faults of the English source were met in two languages.

The lessons:

- ar: gtr-s3-m11-09, gtr-s2-m05-09, gtr-s4-m19a-13, pno-s3-m11-11, gtr-s3-m14-04
- de: gtr-s3-m13-13, voc-s1-m01-02, pno-s1-m01-05, voc-s3-test, voc-s2-m05-04
- en: voc-s4-m15-11, gtr-s1-m02-07, pno-s2-m08-12, voc-s1-m01-04, pno-s2-m09-03
- es-419: ear-s2-m05-07, gtr-s2-m05-03, ear-s1-m02-01, gtr-s4-m19b-14, voc-s2-m06-11
- fr: voc-s2-m07-02, pno-s2-m05-11, gtr-s3-m10-06, pno-s2-m06-11, gtr-s3-m10-09
- hi: gtr-s1-m03-03, voc-s2-m06-08, voc-s2-m08-07, voc-s4-m19-01, gtr-s4-m15-02
- id: ear-s2-m07-06, voc-s1-m02-01, ear-s2-m05-02, pno-s2-m05-12, ear-s1-m01-07
- it: gtr-s1-m01-03, voc-s4-m15-13, pno-s2-m06-06, ear-s2-m06-08, gtr-s4-m19b-12
- ja: pno-s3-m14-06, gtr-s2-m05-07, gtr-s4-m16-13, voc-s4-m15-14, gtr-s4-m17-12
- ko: pno-s2-m08-02, gtr-s4-m19b-07, pno-s2-m07-03, pno-s2-m08-13, gtr-s4-m15-03
- pl: gtr-s4-m19b-08, gtr-s1-m01-06, voc-s4-m17-08, pno-s2-test, voc-s4-m16-09
- pt-BR: gtr-s1-test, gtr-s3-m13-06, gtr-s1-m01-01, gtr-s2-m09-05, gtr-s2-m06-14
- tr: voc-s4-m19-14, gtr-s3-m13-02, voc-s2-m06-08, voc-s4-m15-10, pno-s2-m06-07
- zh-Hans: gtr-s2-m08-03, gtr-s4-m15-07, gtr-s4-m17-03, pno-s3-m11-01, gtr-s2-m05-11

## Would the search have had to find it?

"yes": one of the six source kinds S1 to S6, or a kind searched in that language, names exactly this. "open": the nearest kind can be read wide enough, but does not name it. "no": nobody had named the kind, or the text lay outside the searched files.

| | yes | open | no | all |
|---|---|---|---|---|
| fault of the English source | 30 | 17 | 2 | 49 |
| fault of one language | 0 | 1 | 38 | 39 |
| all | 30 | 18 | 40 | 88 |

**Said plainly: the search missed faults it was made to find.** 30 of the 88 confirmed findings are of a kind that the search had named, and all of them stand in the English source, which nine readers had read whole. For the faults of a single language we know of no earlier kind that names them, except es-419-15; that is the answer given where nothing named was found, not a separate proof for each one. The search is therefore no proof that the lessons are free of the kinds it names.

## Every confirmed fault

| Finding | Lesson | Text | Class | Where it lies | What is wrong | Should the search have found it? | Reason |
|---|---|---|---|---|---|---|---|
| ar-02 | gtr-s3-m11-09 | `758967bbd3da9254` | unclear | source | The lesson has only one tempo, ♩=60 (opening and target are the same). The learner looks for a second, slower tempo that the page never gives. | yes | S4: a self-check for something the lesson does not have |
| ar-03 | gtr-s2-m05-09 | `414796dffdb23cd9` | unclear | source | The lesson asks for four downstrokes in every bar, so there is a strum on beat 4. Lifting the fingers exactly on that beat would spoil the strum; the learner cannot tell whether to strum beat 4 or leave it out. The lift belongs right after the strum. | yes | S3: false in music or on the instrument |
| ar-05 | gtr-s4-m19a-13 | `7f0e98d0491813a9` | unclear | language | Without 'of the lesson' the words run together as 'every half time once'. The learner has to guess that each half of the piece (bars 1–8 and 9–16) is played once, without its repeat. | no | we know of no earlier kind of this language that names it |
| ar-06 | gtr-s4-m19a-13 | `e8763a7fc6208618` | unclear | language | In standard Arabic 'علّمها' reads first as 'teach her/it'. The learner should put a mark on the F♯ in the score. | no | we know of no earlier kind of this language that names it |
| ar-07 | pno-s3-m11-11 | `4f6780a6beec5db8` | unclear | source | The text says 6/8, but the notes behind the page are set in 3/4. If the staff shows that signature, the learner sees another metre than the text names, and nothing on the page says why; the task only explains that the click counts quarters. | yes | S5: a bar, string, finger or note that does not fit the lesson data |
| de-02 | gtr-s3-m13-13 | `de44c095544abd90` | unclear | language | 'Geht um' normally means 'is about', so the sentence stumbles. It should say that you move over by just one string. | no | we know of no earlier kind of this language that names it |
| de-04 | voc-s1-m01-02 | `6535f50c2cd36b09` | unclear | language | 'Getragen' does not describe a body posture in German (in music it means slow and solemn). The learner cannot tell what kind of stance is meant; it is a balanced, well-supported one. | no | we know of no earlier kind of this language that names it |
| de-05 | voc-s1-m01-02 | `becea930c9839d30` | unclear | language | Same as in the goal with camera: 'getragene Haltung' does not tell a German reader what stance is meant. | no | we know of no earlier kind of this language that names it |
| de-10 | pno-s1-m01-05 | `219a312814b6820a` | unclear | source | Explanation 5 says each new key starts as the last one is released, that is, at the same moment. This check asks for a full release beforehand, so the learner does not know whether a small gap is wanted. | no | explanation and self-check disagree: no kind names it |
| de-13 | voc-s3-test | `724f0fe5a44654ad` | unclear | language | 'Eine Auswahl von' reads as a set of several pieces. The part is one piece, so the learner must guess how much to sing. | no | we know of no earlier kind of this language that names it |
| de-15 | voc-s3-test | `5c9dfa1796123032` | unclear | source | Part 1 (scale and arpeggio) and the 1-5-1 are the same every time, and the piece in part 5 is chosen from known ones. The learner may expect or fear new material where there is none. | open | "new material" is true for some parts only: a claim about the test, no kind names it |
| de-16 | voc-s3-test | `e4d60ae04cc3ea16` | unclear | source | The shorter version appears only here, with no word on who may choose it or when; explanation 2 names only 1→8→1. | open | a shorter form named in the task only: nearest is S1, but nothing contradicts |
| de-17 | voc-s3-test | `e4d60ae04cc3ea16` | unclear | language | Reads as several pieces, while one piece is meant. | no | we know of no earlier kind of this language that names it |
| de-18 | voc-s3-test | `0a1763948a5e70d9` | unclear | source | The rule first makes a line without a jump a condition for passing, then says a jump never fails the task. The learner cannot tell what is needed to pass the register part. | open | a condition and its opposite in one text: nearest is S6 |
| de-22 | voc-s2-m05-04 | `6859386baa4619f6` | unclear | source | It does not say where the space should be; it could be read as a gap between notes. Space inside the mouth is meant. | yes | S6: words that can be taken in another sense, internal wording |
| en-02 | voc-s4-m15-11 | `53eb58ae9a349ac6` | unclear | source | This can be read as 'extending your range never counts as forcing', a licence to stretch. The safety message is the opposite: never force the voice to gain range. | yes | S6: words that can be taken in another sense, internal wording |
| en-03 | voc-s4-m15-11 | `2760f316cc894063` | unclear | source | The list is written about the learner, so with no subject this can be read as the learner not hearing something. It is the app that could not hear the voice. | open | "Couldn't hear" has no subject: nearest is S6, but the search took it as the app's label |
| es-419-01 | ear-s2-m05-07 | `ffd011494978340c` | unclear | source | The page has just said the half steps are always at degrees 3–4 and 7–8, and the answers read "between notes 3 and 4". Nothing says that the four notes can start on any degree and are numbered 1 to 4 as heard, so a learner can take note numbers for degrees and always answer 3–4. | open | two numberings on one page: nearest is S6 |
| es-419-06 | gtr-s2-m05-03 | `46327296b55746b9` | unclear | source | Literally "keep the tips up", which can be read as lifting the fingertips off the strings. The fingers should stand on their tips, curved, so that they clear string 1. | yes | S6: words that can be taken in another sense, internal wording |
| es-419-10 | gtr-s4-m19b-14 | `ed6889e0e960c4d6` | unclear | source | "Acorde abierto" is the course's term for a chord with open strings, but G5, A5, C5 and D5 here have none. Unmuted, ringing chords are meant. | yes | S6: words that can be taken in another sense, internal wording |
| es-419-11 | gtr-s4-m19b-14 | `90a972017223b467` | wrong | source | With the hand right at the bridge, as #5 teaches, a palm-muted note is short and dull but its pitch stays recognisable. A learner who believes this sentence would accept dead, over-muted strokes as correct. | yes | S3: false in music or on the instrument |
| es-419-15 | voc-s2-m06-11 | `d1fa64216e7a4e7c` | unclear | language | In running text the syllable "la" looks like the article: "do a la grave" reads as "do to the low one". The learner may not see that the note la below do is meant. | open | the kind was searched, but only for other syllables than "la" |
| es-419-16 | voc-s2-m06-11 | `5692dcdc596968ac` | unclear | source | A single note cannot match an interval, and the page never says what the "comparison interval" is. The learner does not know what to tick. | yes | S4: a self-check for something the lesson does not have |
| es-419-17 | voc-s2-m06-11 | `56a95a0210a8af14` | wrong | source | True only for the three rising intervals. In sol-mi, do-la and fa-re the held note is the lower one: a semitone too high makes a whole step, not a major third, and lowering the top note does not help. | yes | S3: false in music or on the instrument |
| es-419-18 | voc-s2-m06-11 | `7c0bfb79caf02a0b` | wrong | source | True only for the rising intervals. When the learner descends (sol-mi, do-la, fa-re) and lands a semitone low, the interval is a major third, and reaching further makes it worse. | yes | S3: false in music or on the instrument |
| fr-01 | voc-s2-m07-02 | `7d6dcea387efa593` | unclear | source | Bars 2 and 4 also contain half notes, and the task gives no syllable for them, so the learner has to guess what to sing there. | open | something needed is not said: no kind names it |
| fr-06 | pno-s2-m05-11 | `c6029c2cdb60a7c4` | unclear | source | The lesson starts at 80, so the easier version names a faster tempo than the start. A learner who struggles at 80 or 85 does not know whether to go up to 90. | yes | S1: the easier variant or sound description says something else than the task |
| fr-12 | gtr-s3-m10-09 | `394a0ab560ca9fd3` | unclear | language | No 'échelle' is mentioned before, and in French music the word also means a scale. The learner must guess that the stepwise tempo increase is meant. | no | we know of no earlier kind of this language that names it |
| hi-02 | gtr-s1-m03-03 | `758967bbd3da9254` | unclear | language | Bare 'संदर्भ' normally means 'context' in Hindi. The learner has to guess that the reference recording is meant. | no | we know of no earlier kind of this language that names it |
| hi-10 | voc-s2-m08-07 | `f5dfe023c2f0f377` | unclear | source | 'पढ़ना' makes the learner think of reading a line of text. What is meant is that the app can hardly pick up a whispered line. | yes | S6: words that can be taken in another sense, internal wording |
| hi-12 | voc-s4-m19-01 | `a878695ebb41b06b` | unclear | language | The clause has no verb, and 'आराम' also means 'rest', so it can be read as 'rest decides how long'. Meant is: sing only as long as it feels comfortable. | no | we know of no earlier kind of this language that names it |
| hi-13 | voc-s4-m19-01 | `cf6e8d32078e5ce2` | unclear | language | 'हर एक नई रचना' reads as 'every single new piece', so the learner stumbles and must reread. Meant is that each question shows a moment in learning a new piece. | no | we know of no earlier kind of this language that names it |
| hi-15 | voc-s4-m19-01 | `6cec3dca7a7b129d` | unclear | language | Bare 'संदर्भ' normally means 'context'; the learner has to guess that the reference recording is meant. | no | we know of no earlier kind of this language that names it |
| hi-17 | voc-s4-m19-01 | `014026567b9a79c2` | unclear | language | 'ज़ोर' is the course's word for loudness and stress, so this can be read as 'the singing keeps getting louder'. Meant is growing effort, which is what makes 'rest for today' the right answer. | no | we know of no earlier kind of this language that names it |
| hi-18 | voc-s4-m19-01 | `b99ee34ea8b9d048` | unclear | source | None of the five answers is about joining phrases: 'one phrase slowly' covers one phrase, not a join, and 'mark the breath points' is just as plausible. The learner must guess, and all 5 answers have to be right. The repair assumes 'practise one phrase slowly' is the wanted answer. | no | a text of the drill, not of a lesson: outside the searched files |
| hi-20 | gtr-s4-m15-02 | `acbabe0b155d9e7c` | unclear | language | 'लकीर' alone is just 'a line'; the crease at the finger joint is meant. 'ऊपर या नीचे' can also be read as along the neck, which would leave the crease on string 2; the finger has to move across the strings. | no | we know of no earlier kind of this language that names it |
| id-05 | voc-s1-m02-01 | `a1d242ef62ece948` | unclear | source | The task says to choose the higher of two notes, but the screen asks whether the second note was higher or lower. A learner following the task could press 'Lebih tinggi' without judging the second note. | open | task and screen ask different questions: the readers had no screens |
| id-07 | voc-s1-m02-01 | `8ff9eef9282f8dd0` | unclear | language | The clause has no subject, and nothing tells a beginner that thin goes with high and deep with low. The learner must guess what is thin or deep and what to conclude. | no | we know of no earlier kind of this language that names it |
| id-08 | ear-s2-m05-02 | `0da66af665491276` | unclear | source | 'The line' points to the do-to-sol line just described, but the on-screen version plays different five-note melodies with the first note given. The learner may expect the sung line and simply enter 1-2-3-4-5. | open | task and drill play different lines: the readers had no drills |
| id-09 | ear-s2-m05-02 | `2760f316cc894063` | unclear | source | This is the app's message for not hearing the voice, but the same page says singing is not measured in this lesson. The learner is left wondering whether the app listens. | yes | S2: an error line the app cannot report, or a fix that does not answer its error |
| id-10 | ear-s2-m05-02 | `ca1fde067f8655f3` | unclear | source | The task is to sing the syllables do re mi, while this says to sing on an open vowel, so the learner may drop the syllables. The phone distance also makes no sense where singing is not measured. | yes | S2: an error line the app cannot report, or a fix that does not answer its error |
| id-13 | pno-s2-m05-12 | `e154bfbdf9ef27c4` | unclear | language | 'F, bukan F♯' normally tells the reader that F is right and F♯ is not. Here F is the mistake, so the correction can be read backwards. | no | we know of no earlier kind of this language that names it |
| id-14 | pno-s2-m05-12 | `c069a485550ddf2f` | wrong | language | Without a past marker this reads as a rule: a minor pentascale keeps the major third, so play E and not E♭. That is false; C minor has E♭ and E minor has G, and the sentence was meant to describe the learner's mistake. | no | we know of no earlier kind of this language that names it |
| it-02 | gtr-s1-m01-03 | `60128016c12fd113` | unclear | language | The check contrasts fingertips with flat pads, but 'polpastrelli' ordinarily means the pads (and does so in text 3), so the contrast collapses and the learner cannot tell which part should touch. | no | we know of no earlier kind of this language that names it |
| it-04 | voc-s4-m15-13 | `9cec98a871eb73ec` | unclear | source | The pass rule asks for both hums with every note in order and within 30 cents, so the page says both that it is not a test and that it is checked. The learner does not know whether accuracy matters. | open | a condition and its opposite on one page: nearest is S6 |
| it-10 | gtr-s4-m19b-12 | `af5b4209417e28e4` | unclear | source | The final note is a quarter note on beat 4 and the next bar must be silent (text 10). 'Let it ring' without an end invites the learner to let it sound into the rest bar. | yes | S5: a bar, string, finger or note that does not fit the lesson data |
| ja-06 | voc-s4-m15-14 | `a28ce5201610a84e` | unclear | language | Without quotation marks the app's label 別の音 reads as plain words, 'that is not counted as another note', so the learner has to guess that it means the omission is not marked as a wrong note. | no | we know of no earlier kind of this language that names it |
| ko-01 | pno-s2-m08-02 | `9e9bb324fd4951c6` | unclear | source | The bracketed numbers are right-hand fingers, but nothing on the page says so, and here they stand directly after beat numbers. The learner may take 3 4 5 for beats or degrees. | open | bracketed numbers not explained: nearest is S6 |
| ko-02 | pno-s2-m08-02 | `758967bbd3da9254` | unclear | language | 기준 alone means a standard or criterion, so the learner does not know what to compare with. The recorded reference is meant (settled word: 기준 음원). | no | we know of no earlier kind of this language that names it |
| ko-03 | pno-s2-m08-02 | `d17557aa0b817a74` | unclear | language | This can be read as 'for four beats of bar 2' or 'for two bars and four beats'. Only the fourth beat of bar 2 is meant. | no | we know of no earlier kind of this language that names it |
| ko-07 | gtr-s4-m19b-07 | `122e0bcc6e83693d` | unclear | language | The bare figure number runs into the string number: '1 3번 줄' looks like string 13 and '2 2번 줄' like string 22. The learner has to work out which number is which. | no | we know of no earlier kind of this language that names it |
| ko-12 | pno-s2-m07-03 | `8973f4cdeeb0fae8` | unclear | language | This says 'no loosened sound', which is not how a rolled chord is described in Korean. The learner must guess that notes sounding one after another are meant. | no | we know of no earlier kind of this language that names it |
| ko-14 | pno-s2-m08-13 | `df864bb3217ab23d` | wrong | source | The left hand already covers C3 to G3, so no move is needed while it holds E3. Told to move the hand, the learner may let go of the held E early; only finger 5 has to be ready over C3. | yes | S5: a bar, string, finger or note that does not fit the lesson data |
| pl-01 | gtr-s4-m19b-08 | `947e2436ef899b10` | wrong | language | 'Naciskanie klamki' is pushing a lever down, a pressing movement of the hand or arm. The vibrato needs the wrist rotation of turning a door knob, so the learner is given the wrong movement. | no | we know of no earlier kind of this language that names it |
| pl-05 | gtr-s1-m01-06 | `d675e85a2079e134` | unclear | source | 'Mixed order' beside 'from E2 to E4' can be read as an order from low to high. The page has only worked on strings 1 to 3 and does not say that all six strings are meant, 6 (E2) to 1 (E4). | yes | S6: words that can be taken in another sense, internal wording |
| pl-07 | gtr-s1-m01-06 | `9adde16fed5b4482` | unclear | language | 'Na próbę' normally means 'as a trial', so it reads as one test stroke before adding strings. Meant is one gentle stroke in each try. | no | we know of no earlier kind of this language that names it |
| pl-10 | voc-s4-m17-08 | `1ae6734bfdc3506b` | unclear | language | This says to keep or hold some air, so the learner may hold the breath back. That stops the sound, which is the very fault; the air has to keep flowing. | no | we know of no earlier kind of this language that names it |
| pl-11 | pno-s2-test | `8501ab9bef09dcbc` | wrong | source | The notes of the A minor scale have G♯ up and down, so it is harmonic minor. The text says only 'a-moll', and a learner may prepare the natural form with G. | yes | S5: a bar, string, finger or note that does not fit the lesson data |
| pl-13 | pno-s2-test | `77cff44374bca3a4` | wrong | source | Same as in explanation 2: the scale to play is A harmonic minor with G♯, but the task does not say so. | yes | S5: a bar, string, finger or note that does not fit the lesson data |
| pl-14 | voc-s4-m16-09 | `a67478cf1ab48569` | unclear | language | The two stacked 'na' phrases give no readable sentence. Meant is that notes on the beats must be as accurate in time as level 4 asks. | no | we know of no earlier kind of this language that names it |
| pl-17 | voc-s4-m16-09 | `28bba9c432c20561` | unclear | language | This can be read as 'then add height', that is, sing higher. Meant is: then sing the line with its real pitches. | no | we know of no earlier kind of this language that names it |
| pt-BR-02 | gtr-s1-test | `2ce7b0e0d0c5688c` | unclear | source | The page neither shows a line nor says where a first-level learner gets one, so they stop here. "Em todas as cordas" can also be read as playing the whole line on each string. | open | something needed is not said: no kind names it |
| pt-BR-03 | gtr-s1-test | `b23b123dceb16ed6` | unclear | source | It is not said how long each chord lasts: one bar each played twice, or two bars each. The learner has to guess when to change, which is what this part tests. | open | something needed is not said: no kind names it |
| pt-BR-04 | gtr-s1-test | `44c20f91e5adb4dd` | unclear | source | The chords of parts 3 and 4 and the six strings are fixed, so the learner cannot choose new material for them. Only the line in part 2 and the order of strings in part 5 can change. | yes | S5: a bar, string, finger or note that does not fit the lesson data |
| pt-BR-05 | gtr-s1-test | `0ca2a845dbfa58c9` | unclear | source | As in #4: no line is given and no source is named, so the learner does not know what to play. | open | something needed is not said: no kind names it |
| pt-BR-06 | gtr-s1-test | `0ca2a845dbfa58c9` | unclear | source | As in #6: the number of bars per chord is missing, so the learner has to guess when to change. | open | something needed is not said: no kind names it |
| pt-BR-07 | gtr-s1-test | `06f4074f00752409` | unclear | source | The learner must judge four parts alone, but the page does not name the lessons that hold the criteria. For the ear part the settings behind the page need 5 of 6, which is not said either. | yes | S6: words that can be taken in another sense, internal wording |
| pt-BR-10 | gtr-s3-m13-06 | `849b68382b4a7a0b` | unclear | source | Nothing on this page is played on the A2 string alone, so the comparison points to something the learner cannot find here. Presumably an earlier shuffle exercise on string 5 is meant. | yes | S5: a bar, string, finger or note that does not fit the lesson data |
| pt-BR-12 | gtr-s1-m01-01 | `da1d8a59af169767` | unclear | source | "Do not count from the ceiling" makes a beginner stop. The warning is about not starting with the string nearest the ceiling when the guitar is held, which is string 6. | yes | S6: words that can be taken in another sense, internal wording |
| pt-BR-13 | gtr-s1-m01-01 | `a0c3c97917651b64` | wrong | language | This says the nut is at the tip of the headstock. It is at the headstock end of the neck, where headstock and neck meet, so the learner would look in the wrong place. | no | we know of no earlier kind of this language that names it |
| pt-BR-15 | gtr-s2-m09-05 | `e992b578737eb2a6` | unclear | source | The page never says that the pairs mean string/fret. A learner could read them as fret/string or as finger numbers. | open | number pairs not explained: nearest is S6 |
| tr-04 | voc-s4-m19-14 | `29bec378c08e6131` | unclear | language | The verb has no object and is not used this way about music in Turkish; the learner must guess that finding the phrases, repeats and breath marks is meant. | no | we know of no earlier kind of this language that names it |
| tr-05 | voc-s4-m19-14 | `4e829ff49c8b9ac6` | unclear | language | A literal rendering of 'shape each phrase toward its end'. In Turkish it does not tell the singer what to do; leading the line toward its end is meant. | no | we know of no earlier kind of this language that names it |
| tr-10 | voc-s4-m19-14 | `563ba1c0dfa16844` | unclear | language | Literal 'do not push toward them': Turkish does not say what is pushed. Not forcing the voice on the way up is meant. | no | we know of no earlier kind of this language that names it |
| tr-11 | voc-s4-m19-14 | `eedf6f645c90d8b1` | wrong | source | The melody has a quarter rest at the end of every second bar. The learner would cut a note short although the written rest already gives time to breathe. | yes | S5: a bar, string, finger or note that does not fit the lesson data |
| tr-12 | voc-s4-m19-14 | `2760f316cc894063` | unclear | source | First person, like the learner's own self-check sentences, so it reads as the learner saying 'I could not hear'. It is the app that could not hear the voice. | open | as en-03 |
| tr-13 | gtr-s3-m13-02 | `0627a7c6f3b15316` | unclear | language | 'Çalış' reads first as the command 'practise/work', so this looks like 'practise straight 50%'. It should say that in straight playing the ratio is 50%. | no | we know of no earlier kind of this language that names it |
| tr-14 | gtr-s3-m13-02 | `b619693c99a726a2` | unclear | source | A fragment naming a criterion the page never explains; the learner cannot tell what is needed to pass. | yes | S6: words that can be taken in another sense, internal wording |
| tr-15 | gtr-s3-m13-02 | `758967bbd3da9254` | unclear | language | 'Dizim' reads first as 'my knee' in Turkish, so the sentence says the knee matched the reference. What the learner played is meant. | no | we know of no earlier kind of this language that names it |
| tr-16 | gtr-s3-m13-02 | `758967bbd3da9254` | unclear | source | The page gives only one tempo for the task and names no slow tempo, so the learner cannot tell when to make this check. Here it is ♩=70 throughout. | yes | S4: a self-check for something the lesson does not have |
| tr-18 | gtr-s3-m13-02 | `b33c98f21447cb9c` | unclear | language | Can be read as 'in the last triplet'. The third part of every triplet is meant. | no | we know of no earlier kind of this language that names it |
| tr-23 | voc-s4-m15-10 | `53eb58ae9a349ac6` | unclear | source | Reads as 'extending the range is not straining', which can sound like permission to stretch. The warning not to force the voice for more range is meant. | yes | S6: words that can be taken in another sense, internal wording |
| tr-27 | voc-s4-m15-10 | `2760f316cc894063` | unclear | source | First person, like the learner's own self-check sentences, so it reads as the learner saying 'I could not hear'. It is the app that could not hear the voice. | open | as en-03 |
| tr-28 | pno-s2-m06-07 | `448493aeec240546` | unclear | language | In Turkish this suggests the harmony term 'passing note'. The note played where the thumb or a finger crosses is meant. | no | we know of no earlier kind of this language that names it |
| tr-29 | pno-s2-m06-07 | `758967bbd3da9254` | unclear | language | 'Dizim' reads first as 'my knee' in Turkish, so the sentence says the knee matched the reference. What the learner played is meant. | no | we know of no earlier kind of this language that names it |
| tr-30 | pno-s2-m06-07 | `758967bbd3da9254` | unclear | source | The page gives only one tempo for the task and names no slow tempo, so the learner cannot tell when to make this check. The task is at ♩=60; ♩=50 appears only in the easier version. | yes | S4: a self-check for something the lesson does not have |
| zh-Hans-03 | gtr-s4-m15-07 | `f59c33e59b283a55` | unclear | language | 挤压拇指 says that the thumb is being squashed. What is meant is that the thumb need not squeeze against the neck, so the learner has to guess who presses what. | no | we know of no earlier kind of this language that names it |
| zh-Hans-08 | gtr-s2-m05-11 | `414796dffdb23cd9` | wrong | source | The task has a downstroke on beat 4 too. Taken literally, the learner lifts the fingers at the moment of that strum and spoils it; the fingers should leave just after the beat 4 strum, in time for beat 1. | yes | S3: false in music or on the instrument |

(The id is that of the text as it was read; a repaired text has a new id.)

## What was repaired after it

Every confirmed fault but one was repaired by its key, in all languages the text has. Its kind was searched with word patterns through all 745 lessons; not every hit was read by eye (see the limits at the end). Not repaired here is hi-18, a text of the voice drill (`lib/app/voice/`), which another package holds; the new text is handed over.

### The English source, with the Turkish

520 of 745 lessons have at least one changed source text; most of them only through a line that many lessons share.

| Kind | Different texts | Lessons |
|---|---|---|
| a self-check about "the slow tempo" where the lesson names none | 5 | 138 |
| "Couldn't hear" without a subject, also where the app does not listen at all | 21 | 363 |
| a sound that is "hard to read" | 8 | 43 |
| number pairs (string/fret) that are not explained | 17 | 17 |
| bracketed finger numbers that are not explained | 5 | 5 |
| a pass rule that is a fragment | 8 | 8 |
| a pass condition that the same text takes back | 2 | 2 |
| "not a test" beside a pass rule | 3 | 4 |
| "open" for "not muted" | 11 | 4 |
| "new material" where only some parts of the test change | 3 | 10 |
| a shorter form without the word when to use it | 3 | 3 |
| a test task that does not say what to play, how long, by which rule | 4 | 1 |
| an interval fix that is true only on the way up | 13 | 10 |
| a self-check that compares a note with an interval | 1 | 9 |
| a self-check with an unnamed comparison | 1 | 8 |
| A minor where the harmonic form is played | 4 | 3 |
| a hand move that is not needed | 3 | 3 |
| lifting the fingers on a beat that has a strum | 1 | 2 |
| a piece in 6/8 while the click counts quarter notes | 2 | 2 |
| a safety line that can be read as permission | 2 | 11 |
| a breath taken from a note although a rest stands there | 2 | 7 |
| faults that stand in one text only, and later corrections | 22 | 17 |
| Turkish text alone (words with a second reading, calques) | 57 | 109 |

A text is counted under one kind only; later additions to a kind stand in the last row but one.

### The other twelve languages

One reader per group of languages wrote the new texts for the changed English lines, repaired the faults and searched each kind; another fresh reader then read every changed text against its English. "Hits" are the lines the patterns found, "read" those read by eye.

#### ar

| Kind | Hits | Read | Repaired |
|---|---|---|---|
| "each / of each" standing without the noun it counts, so the listener cannot tell each what | 351 | 351 | 4 |
| the verb علّم used for "mark" or "tick" with a direct object, which reads first as "teach" | 253 | 253 | 51 |
| new translations |  |  | 142 |

Second reader: 197 texts read, 15 corrected, 1 of these for meaning.

#### de

| Kind | Hits | Read | Repaired |
|---|---|---|---|
| a movement put into German word for word (move, go), so that the verb means something else or nothing ('geht um' = is about) | 99 | 99 | 4 |
| 'supported' of a body posture put into German with a word that is not used of a posture | 79 | 79 | 4 |
| 'Auswahl' (several pieces) where one chosen piece is meant | 46 | 46 | 2 |
| a wrong word for a group: 'Satz' (a sentence, in music a movement) for a set of questions or a practice run | 93 | 93 | 16 |
| new translations |  |  | 142 |

Second reader: 167 texts read, 5 corrected, 0 of these for meaning.

#### es-419

| Kind | Hits | Read | Repaired |
|---|---|---|---|
| a syllable name without an article reads as an ordinary Spanish word: la (the), mi (my), si (if) | 400 | 400 | 71 |
| new translations |  |  | 142 |

Second reader: 213 texts read, 6 corrected, 2 of these for meaning.

#### fr

| Kind | Hits | Read | Repaired |
|---|---|---|---|
| a noun used as if the page had introduced it, whose other musical sense misleads (échelle = scale, forme, réservoir) | 1085 | 221 | 7 |
| new translations |  |  | 142 |

Second reader: 149 texts read, 1 corrected, 1 of these for meaning.

#### hi

| Kind | Hits | Read | Repaired |
|---|---|---|---|
| bare संदर्भ, which means 'context' in daily use, for the reference audio | 75 | 75 | 46 |
| आराम for comfort reads as 'rest' | 46 | 46 | 2 |
| हर एक joins with the next noun and the subject is lost | 87 | 87 | 5 |
| ज़ोर, the course's word for loudness and stress, used for growing effort | 109 | 109 | 12 |
| the finger crease called a line (लकीर), or 'up or down' without saying across the strings | 44 | 44 | 5 |
| new translations |  |  | 142 |

Second reader: 212 texts read, 9 corrected, 2 of these for meaning.

#### id

| Kind | Hits | Read | Repaired |
|---|---|---|---|
| two words left to stand alone without a subject, so the listener cannot tell what to listen for | 62 | 62 | 1 |
| a mistake told as "X, bukan Y", so the wrong note reads like the right one | 319 | 319 | 15 |
| a mistake told in a bare present sentence, so it reads like an instruction or a rule | 1855 | 876 | 79 |
| new translations |  |  | 142 |

Second reader: 235 texts read, 12 corrected, 1 of these for meaning.

#### it

| Kind | Hits | Read | Repaired |
|---|---|---|---|
| a contrast or instruction collapses because one word also covers the other side (polpastrello = pad and tip; alto = high and loud; scala = scale and tempo ladder; non solo, non più) | 580 | 580 | 21 |
| new translations |  |  | 142 |

Second reader: 163 texts read, 8 corrected, 0 of these for meaning.

#### ja

| Kind | Hits | Read | Repaired |
|---|---|---|---|
| an app result label standing as plain words without quotes, or a pronoun with no clear referent | 454 | 308 | 8 |
| new translations |  |  | 142 |

Second reader: 150 texts read, 7 corrected, 4 of these for meaning.

#### ko

| Kind | Hits | Read | Repaired |
|---|---|---|---|
| a bare word for 'reference' (기준 = standard, 기준음 = one tone, 기준 라인) where the recording is meant | 153 | 153 | 14 |
| a beat or bar number that reads as a length (4박 동안 = for four beats) | 28 | 28 | 8 |
| an item, opus or time-signature number that runs into the next number (1 3번 줄, Op. 101 17번, 3/4 8마디) | 84 | 84 | 14 |
| a word-for-word image for a rolled chord or a sound | 87 | 87 | 1 |
| seen on the way: 개방음 (open string) for a chord that is only not muted, in the lessons whose new English says 'unmuted' | 5 | 5 | 3 |
| new translations |  |  | 142 |

Second reader: 182 texts read, 4 corrected, 1 of these for meaning.

#### pl

| Kind | Hits | Read | Repaired |
|---|---|---|---|
| a picture from daily life that shows another movement than the English one | 104 | 104 | 2 |
| a set phrase with na that means something else than "per" or "on" | 15 | 15 | 2 |
| air that is held or kept instead of kept flowing | 79 | 79 | 3 |
| pass rules and other lines with stacked na-phrases or without a readable sentence | 340 | 340 | 18 |
| bare wysokość that reads as height | 239 | 239 | 19 |
| new translations |  |  | 142 |

Second reader: 177 texts read, 8 corrected, 0 of these for meaning.

#### pt-BR

| Kind | Hits | Read | Repaired |
|---|---|---|---|
| a part of the guitar is named or placed wrongly, so the learner looks or moves to the wrong place (nut, headstock, bridge, neck/arm, fret wire) | 394 | 394 | 3 |
| seen on the way: 'aberta' (open string) for a note that is not muted | 1 | 1 | 1 |
| new translations |  |  | 142 |

Second reader: 146 texts read, 5 corrected, 0 of these for meaning.

#### zh-Hans

| Kind | Hits | Read | Repaired |
|---|---|---|---|
| a verb of squeezing or pushing with the wrong object or none, so it is unclear who presses what | 402 | 402 | 4 |
| new translations |  |  | 142 |

Second reader: 146 texts read, 8 corrected, 3 of these for meaning.

## What this read supports and what it does not

In 70 lessons (five per language) a fresh reader and a second one still found 88 faults that hold, 11 of them wrong and 77 unclear; so this read does not support the search as proof that the lessons are free of faults, and it supports only that these faults and the texts of the same kinds that we found with them are repaired.

- There is no number for the repaired state. No new sample was drawn.
- The lessons outside the five per language were searched for these kinds, not read whole.
- The search has gaps of its own. "Hits" come from word patterns, so the same fault in other words is not found. In French 221 of 1,085 hits were read, in Japanese 308 of 454, in Indonesian 876 of 1,855 for one kind. In Arabic, German, Spanish, Hindi, Indonesian and Polish many long texts were read only as the piece around the found word.
- The second readers saw the changed texts, not the unchanged ones around them. Their corrections, and the English lines changed after them (nine, then twelve after the final review, three of them once more) with their translations, had no third reader of their own language; the final review read all English and Turkish texts, and 45 entries in each other language; it then read the new translations of those lines, but not the last three.
- After the final review the shared error line says "The sound did not come through clearly." It is true also where the app does not listen. The advice beside it still speaks of the phone in some of those lessons.
- Found by the final review and not repaired here: eleven piano lessons speak of "the score" or "the score and fingering on screen", while the app shows the line by its note names. That belongs to the piano package.
- No screen of the app shows the error lines (`commonErrors`), the easier version (`adaptation`) or the sound description (`referenceAudio.brief`) today. They were read, counted and repaired all the same, because they are part of the lesson data.
- Nothing of this was looked at on a device.
