# Language sample of the lessons (O2-095)

Written 2026-12-25 by Claude (acc4). Every reader was one of our own fresh reading sessions that wrote none of the texts. **No outside person took part, and none is claimed.**

Round 3, the last draw, its result and the repairs after it: `2026-12-25-language-sample-round-3.md`.

## Rule (written before anything was drawn)

- Frame: every lesson file in `content/v1/{gtr,ear,voc,pno}/` (745 files at the draw of round 2).
- Each of the 14 languages draws its own 30 lessons, in proportion to the course size: 11 guitar, 3 ear, 10 voice, 6 piano.
- The draw is made by a script: key = sha256 of `O2-095|round 2|<language>|<lesson>`, lessons sorted by key in each course, the first ones taken. Lessons read in round 1 in that language are left out. Nothing was picked by hand.
- MEANING: a learner who follows the text does or believes something else than the lesson means. Limit 0.
- SMALL: grammar, spelling, two words for one thing, unnatural to the point that a reader stops. Limit 2 % of the texts read.
- Every finding is repaired or refused with a reason, and the same fault is searched in the rest of the language.

## Result of round 2, drawn once (state of the texts: commit `e4189cf2`)

"From the source" counts the meaning faults that stood in the English and Turkish and were carried over faithfully by the translation.

| Language | Lessons | Texts read | MEANING (from the source) | SMALL | SMALL share | Inside both limits |
|---|---|---|---|---|---|---|
| en | 30 | 458 | 5 (5) | 4 | 0.9 % | no |
| tr | 30 | 449 | 2 (2) | 5 | 1.1 % | no |
| de | 30 | 473 | 1 (1) | 15 | 3.2 % | no |
| fr | 30 | 493 | 1 (1) | 14 | 2.8 % | no |
| it | 30 | 475 | 0 (0) | 15 | 3.2 % | no |
| es-419 | 30 | 504 | 0 (0) | 8 | 1.6 % | yes |
| pt-BR | 30 | 460 | 0 (0) | 4 | 0.9 % | yes |
| pl | 30 | 467 | 0 (0) | 14 | 3.0 % | no |
| id | 30 | 479 | 2 (2) | 10 | 2.1 % | no |
| hi | 30 | 466 | 2 (2) | 13 | 2.8 % | no |
| ja | 30 | 468 | 0 (0) | 13 | 2.8 % | no |
| ko | 30 | 480 | 5 (2) | 21 | 4.4 % | no |
| zh-Hans | 30 | 467 | 5 (4) | 12 | 2.6 % | no |
| ar | 30 | 456 | 0 (0) | 9 | 2.0 % | yes |

**Said plainly: the sample does not meet the limits.** Three languages are inside both (es-419, pt-BR, ar). The other eleven are over at least one: English, Turkish, German, French, Indonesian, Hindi, Korean and Chinese hold meaning faults, and most of these languages have more than 2 % small faults. Most meaning faults come from the English and Turkish lesson texts, not from the translation; faults of the translation itself are three in Korean and one in Chinese.

What was done: the findings below were repaired or refused, faults that a search can find (a word, a number, a button name) were searched in the whole of the language, a fault of sense only in the lessons that share the sentence, and fresh readers of ours read the changed lines: 1,125 lines of the repairs of this sample, 0 meaning faults, 26 small ones, repaired; about 100 last small repairs found by search or by the review of the whole change were read only by the session that made them. These counts come from the reports of the readers and are not listed line by line here. A refused finding stays counted in the table: three of the five Chinese meaning findings were refused, the reason stands in their rows. No new sample was drawn after the repairs, so there is no number yet that shows the repaired state inside the limits.

## Round 1, for comparison (texts of app main `16fee464`)

| Language | Texts read | MEANING | SMALL |
|---|---|---|---|
| en | 486 | 12 | 13 |
| tr | 484 | 5 | 19 |
| de | 476 | 12 | 40 |
| fr | 480 | 6 | 36 |
| it | 484 | 2 | 47 |
| es-419 | 462 | 5 | 36 |
| pt-BR | 477 | 6 | 31 |
| pl | 472 | 2 | 59 |
| id | 481 | no file kept | |
| hi | 465 | 6 | 57 |
| ja | 490 | 11 | 24 |
| ko | 496 | no file kept | |
| zh-Hans | 464 | no file kept | |
| ar | 460 | no file kept | |

## Every finding of round 2

### en

Lessons: gtr-s4-m16-02, gtr-s4-m16-05, gtr-s1-m03-03, gtr-s4-m16-13, gtr-s2-m06-14, gtr-s4-m16-10, gtr-s1-m01-02, gtr-s3-m14-12, gtr-s2-m05-09, gtr-s2-m09-13, gtr-s1-m01-04, ear-s1-m01-03, ear-s2-m08-03, ear-s2-m07-07, voc-s4-m16-14, voc-s4-m17-11, voc-s3-m10-05, voc-s4-m17-09, voc-s4-m19-09, voc-s2-m07-05, voc-s1-m02-12, voc-s4-m15-11, voc-s2-m05-04, voc-s3-m14-09, pno-s2-m08-08, pno-s2-m09-02, pno-s2-m09-01, pno-s1-m04-11, pno-s3-m13-05, pno-s3-m10-04.

| Place | Class | What was wrong | Result |
|---|---|---|---|
| gtr-s4-m16-02 commonErrors.1.fix | MEANING | SOURCE: in an A-shape barre the index tip lies at strings 5 and 6 (01.07: 'Keep string 6 silent with the index tip'); string 1 lies under the base of the finger. A silent string 1 does not come from the tip. Turkish has the same fault ('ucu kalkıyor'): 'İşaret parmağının dibi kalkıyor.' | repaired in the English and Turkish and in every language |
| gtr-s4-m16-05 commonErrors.2.fix | MEANING | SOURCE: same fault as 01.14: string 1 lies under the base of the index finger, not under its tip. Turkish has it too. | repaired in the English and Turkish and in every language |
| gtr-s1-m03-03 adaptation | SMALL | SOURCE: a clap has only one sound, so 'on one repeated sound' tells the learner nothing and makes him stop. Turkish the same ('tek bir sesle'). | repaired in the English and Turkish and in every language |
| gtr-s4-m16-13 goal | SMALL | SOURCE: the list mixes roots and a chord name: Cm is not a root, and the other minor chord, Bm, is missing. The roots are B♭, B and C (04.04 to 04.06). Turkish: 'B♭, B ve C kökleri üzerinde'. | repaired in the English and Turkish and in every language |
| gtr-s2-m09-13 referenceAudio.brief | MEANING | SOURCE: promises original motifs from the app; 10.06 says they are recorded earlier or played by someone, and the lesson file stores no motifs. (referenceAudio.brief, not shown on a screen today.) | repaired in the English and Turkish and in every language |
| ear-s2-m07-07 practice.task | SMALL | SOURCE: the app's words are 'Your answer: … · Expected: …' and the button 'Play the expected' (lib/app/drill/drill_copy.dart), not 'correct'. The word stands 25 times in the lessons. Turkish: 'beklenen', not 'doğrusu'. | repaired in the English and Turkish and in every language |
| voc-s4-m17-09 practice.pass.text | MEANING | SOURCE: asks for Level 4 pitch accuracy, but 18.07 says nothing is scored here. STATE-source.md already decided that 18.07 is right (the lesson is not measured, the pass line is not shown), so this line is the wrong one. | repaired in the English and Turkish and in every language |
| voc-s1-m02-12 referenceAudio.brief | MEANING | SOURCE: 'from across your comfortable range' stands against 21.03: all ten notes lie between do and sol. (referenceAudio.brief, not shown on a screen today.) Turkish the same ('her yerinden'). | repaired in the English and Turkish and in every language |
| pno-s3-m13-05 explanation.4 | SMALL | SOURCE: 'The other fingers' has nothing to refer to: no finger was named as staying, and the thumb moves too (C4 to B3). Turkish the same ('Diğer parmaklar'). | repaired in the English and Turkish and in every language |

### tr

Lessons: gtr-s2-m09-04, gtr-s4-m16-02, gtr-s4-m16-10, gtr-s4-m17-11, gtr-s3-m13-02, gtr-s1-m03-05, gtr-s4-m19b-12, gtr-s1-m03-09, gtr-s3-m11-10, gtr-s3-m11-09, gtr-s1-m02-03, ear-s1-m02-02, ear-s2-m05-05, ear-s2-m06-05, voc-s1-m03-10, voc-s4-m15-07, voc-s2-m06-03, voc-s4-m16-11, voc-s1-m03-05, voc-s4-m18-01, voc-s4-m15-14, voc-s2-m07-06, voc-s1-m02-05, voc-s3-m11-09, pno-s3-m14-04, pno-s1-m01-04, pno-s2-m07-08, pno-s2-m09-01, pno-s2-m08-06, pno-s1-m04-01.

| Place | Class | What was wrong | Result |
|---|---|---|---|
| gtr-s4-m16-02 commonErrors.1.fix | MEANING | SOURCE: in an A-shape barre the index tip lies at strings 5 and 6 (02.07); string 1 lies under the base of the finger. English: 'The index finger lifts near its base.' Also gtr-s4-m16-05 commonErrors.2.fix. | repaired in the English and Turkish and in every language |
| gtr-s3-m11-09 commonErrors.1.fix | SMALL | SOURCE: 'the root's sounding note' / 'kökün duyulan notası' makes a reader stop: nothing sounds yet, the learner looks for the root on string 6 (10.04). English: 'Find the root on string 6 first, then build the shape from it.' Also 'yukarıya düştü' (fell upward). | repaired in the English and Turkish and in every language |
| ear-s2-m05-05 referenceAudio.brief | MEANING | SOURCE: says a short original melody follows the cadence; task 13.08, goal 13.02 and the drill (tonic_or_not: 'Listen to the cadence, then the note') play one note. English: 'Each question plays a cadence, then one note; the drill synthesizes both.' (referenceAudio.brief, not shown on a screen today.) | repaired in the English and Turkish and in every language |
| ear-s2-m06-05 practice.task | SMALL | SOURCE: the app's words are 'Senin cevabın: … · Beklenen: …' and the button 'Beklenen cevabı çal' (lib/app/drill/drill_copy.dart), not 'doğrusu'. English: “expected”, not “correct”. 25 lesson texts. | repaired in the English and Turkish and in every language |
| voc-s4-m15-07 explanation.4 | SMALL | SOURCE: the rest of 16.06 (leave the note out, end the exercise there, stop for today if the throat is tight) stands word for word again in 16.08 of the same page. Keep it in 16.08. English: 'The app places the notes inside your comfortable range.' | refused: a safety sentence that stands twice in one lesson is no fault |
| voc-s4-m18-01 commonErrors.1.error | SMALL | Two words for one thing: the other 'low' error lines say 'alçak'; this is the only 'Farklı nota' line found with 'pes'. | repaired in the English and Turkish and in every language |
| pno-s3-m14-04 referenceAudio.brief | SMALL | 'düzenleme' means an arrangement; the English says edition, and 25.08 of the same lesson calls it 'Ostinato dizgisi'. (referenceAudio.brief, not shown on a screen today.) | repaired in the English and Turkish and in every language |

### de

Lessons: gtr-s1-m04-11, gtr-s1-m01-03, gtr-s2-m09-08, gtr-s4-m18-11, gtr-s4-m17-03, gtr-s3-m10-03, gtr-s2-m07-05, gtr-s4-m19b-01, gtr-s2-m07-12, gtr-s3-m12-12, gtr-s3-m10-02, ear-s1-m04-01, ear-s2-m07-04, ear-s2-m05-03, voc-s4-m16-02, voc-s3-m11-05, voc-s3-m14-06, voc-s2-m07-05, voc-s3-m13-04, voc-s1-m04-04, voc-s1-m02-04, voc-s3-m12-03, voc-s4-m15-06, voc-s2-m06-07, pno-s1-m03-08, pno-s2-m07-04, pno-s2-m07-01, pno-s3-m14-07, pno-s3-m14-10, pno-s3-m11-10.

| Place | Class | What was wrong | Result |
|---|---|---|---|
| gtr-s4-m17-03 selfCheck.3 | SMALL | "Zeile" is a line of text; the played line is "Linie" everywhere else | repaired |
| gtr-s2-m07-12 explanation.1 | SMALL | the loose "eine Oktave höher" contradicts "unter dem Grundton"; it must belong to the root (root an octave up) | repaired |
| voc-s3-m11-05 explanation.6 | MEANING, source | SOURCE: this lesson has no slides, only 1-3-5-3-1 on "nay", so "slide smaller... no more slides today" gives a safety stop that cannot be followed; the English needs the same fix ("then sing the pattern smaller, lighter and slower; after the second crack, end this exercise for today") | repaired in the English and Turkish and in every language |
| voc-s2-m07-05 goal | SMALL | "original" = written for this app; "originale" reads as "the authentic one" and lessons 03, 10, 19 say "eigens geschrieben" | repaired |
| voc-s2-m07-05 referenceAudio.brief | SMALL | "original" = written for this app; "originale" reads as "the authentic one" and lessons 03, 10, 19 say "eigens geschrieben" | repaired |
| voc-s2-m07-05 selfCheck.2 | SMALL | "beat" is "Schlag" in the rest of this lesson and in all 30 lessons | repaired |
| voc-s1-m04-04 goal | SMALL | "original" = written for this app; "originale" reads as "the authentic one" and lessons 03, 10, 19 say "eigens geschrieben"; the title of this lesson too | repaired |
| voc-s1-m04-04 referenceAudio.brief | SMALL | "original" = written for this app; "originale" reads as "the authentic one" and lessons 03, 10, 19 say "eigens geschrieben"; the title of this lesson too | repaired |
| voc-s1-m02-04 title | SMALL | without an object the title reads as "meeting in your own octave" | repaired |
| voc-s3-m12-03 practice.task | SMALL | same screen labels are written "Deine Antwort" and "Richtig" in 13.08 and the ear lessons | repaired |
| voc-s4-m15-06 referenceAudio.brief | SMALL | same vowel is "a" in the task of this lesson (23.10) and in lesson 17 | repaired |
| voc-s4-m15-06 commonErrors.2.fix | SMALL | "leicht etwas höher" reads as "slightly a bit higher"; the instruction to sing lightly is lost | repaired |
| voc-s4-m15-06 commonErrors.3.fix | SMALL | a sounding note is "Ton" in the rest of the lesson | repaired |
| voc-s2-m06-07 practice.task | SMALL | heard notes are "Töne" in this lesson (24.03, 24.08); labels are "Deine Antwort" and "Richtig" elsewhere | repaired |
| voc-s2-m06-07 commonErrors.2.fix | SMALL | a heard note is "Ton" in this lesson | repaired |
| pno-s1-m03-08 practice.task | SMALL | position and first notes run together as "C2 bis G2 C2 D2", so the start of the line is unclear | repaired |

### fr

Lessons: gtr-s2-m08-08, gtr-s2-m05-01, gtr-s2-m08-13, gtr-s4-m19a-08, gtr-s1-m02-12, gtr-s4-m19b-16, gtr-s4-m16-08, gtr-s4-m16-09, gtr-s4-m17-11, gtr-s4-m19a-07, gtr-s4-m19a-01, ear-s2-m05-05, ear-s1-m02-02, ear-s1-m04-02, voc-s1-m03-03, voc-s1-m01-04, voc-s2-m07-07, voc-s4-m18-16, voc-s1-m02-10, voc-s3-m11-08, voc-s3-m14-08, voc-s1-m02-04, voc-s4-m15-12, voc-s4-m19-16, pno-s2-m08-11, pno-s1-m01-02, pno-s1-m04-11, pno-s2-m05-10, pno-s2-m06-05, pno-s2-m07-07.

| Place | Class | What was wrong | Result |
|---|---|---|---|
| gtr-s2-m08-13 practice.task | SMALL | tempo 'steps' is 'paliers' in 01 and 30 and mostly in the app; here 'pas' | repaired |
| ear-s2-m05-05 referenceAudio.brief | MEANING, source | English is at fault: the brief promises a short original melody after the cadence, but goal, task and the drill (tonic_or_not: 'Listen to the cadence, then the note') play one single note. English should say 'then one note'. | repaired in the English and Turkish and in every language |
| voc-s1-m01-04 explanation.4 | SMALL | 'flat line' is 'ligne plate' in 16.07 and 16.11 (what passes); a straight line may also slope | repaired |
| voc-s1-m01-04 selfCheck.1 | SMALL | 'easy speaking volume' is 'volume de parole facile' in 16.06 of the same lesson | repaired |
| voc-s1-m01-04 commonErrors.1.fix | SMALL | same 'flat line' as 16.07 and 16.11, two words for one thing | repaired |
| voc-s4-m18-16 goal | SMALL | the learner's lower part is 'partie basse' in 18.05; two names for one part | repaired |
| voc-s4-m18-16 practice.task | SMALL | the upper part is 'partie haute' in 18.09; two names for one part | repaired |
| voc-s3-m11-08 explanation.1 | SMALL | word-for-word 'getting softer'; in French it reads as becoming a gentler person | repaired |
| voc-s3-m14-08 explanation.3 | SMALL | 'tient 2 trois temps' puts two numbers side by side and cannot be read at once | repaired |
| voc-s3-m14-08 explanation.4 | SMALL, source | the sign is called 'marque de respiration' in 21.02 and 21.05, here 'repère'. SOURCE: English says 'marks', but 21.05 says the passage has only one breath mark; should be 'mark' | repaired in the English and Turkish and in every language |
| voc-s3-m14-08 explanation.5 | SMALL | the same vowel is written 'ah' in 21.08 and 21.09 and in 23.10 | repaired |
| voc-s3-m14-08 referenceAudio.brief | SMALL | 'synthesized voice' is 'voix de synthèse' in all other lessons here | repaired |
| voc-s3-m14-08 practice.task | SMALL, source | the sign is called 'marque de respiration' in 21.02 and 21.05, here 'repère'. SOURCE: English says 'marks', but 21.05 says the passage has only one breath mark; should be 'mark' | repaired in the English and Turkish and in every language |
| voc-s3-m14-08 selfCheck.1 | SMALL, source | the sign is called 'marque de respiration' in 21.02 and 21.05, here 'repère'. SOURCE: English says 'marks', but 21.05 says the passage has only one breath mark; should be 'mark' | repaired in the English and Turkish and in every language |
| voc-s3-m14-08 commonErrors.1.fix | SMALL | the breath mark is 'marque de respiration' in 21.02 and 21.05, here 'repère' | repaired |

### it

Lessons: gtr-s4-m17-02, gtr-s2-m07-02, gtr-s4-m16-05, gtr-s2-m07-10, gtr-s1-m03-12, gtr-s3-test, gtr-s3-m10-13, gtr-s2-m05-03, gtr-s3-m10-11, gtr-s4-m15-01, gtr-s4-m19a-12, ear-s2-m07-08, ear-s1-m01-05, ear-s1-m02-01, voc-s2-m08-02, voc-s4-m17-14, voc-s2-m07-08, voc-s4-m19-06, voc-s2-m08-09, voc-s2-m08-10, voc-s2-m08-03, voc-s4-m15-06, voc-s1-m01-01, voc-s2-m07-01, pno-s1-m03-08, pno-s2-m09-07, pno-s3-m10-05, pno-s2-m05-08, pno-s3-m11-04, pno-s1-m03-03.

| Place | Class | What was wrong | Result |
|---|---|---|---|
| ear-s1-m01-05 explanation.4 | SMALL | 'battito' is the musical beat everywhere else; without 'di mani' it reads as if the beats change spacing | repaired |
| voc-s2-m08-02 explanation.1 | SMALL | tautology in Italian: 'piano means piano, forte means forte' explains nothing | repaired |
| voc-s2-m08-02 selfCheck.1 | SMALL | soft (low loudness) is 'piano' in this lesson; 'morbido' is timbre | repaired |
| voc-s2-m08-02 commonErrors.2.fix | SMALL | 'più morbido' is timbre, the fix is about loudness; the sentence is also hard to parse | repaired |
| voc-s2-m08-02 commonErrors.3.fix | SMALL | third word for soft ('leggero') in one lesson, and 'mantieni il suono ... un tono' is not Italian syntax | repaired |
| voc-s2-m08-09 explanation.1 | SMALL | musical phrase and spoken sentence are both 'frase': 'gives the phrase a shape, like a phrase' | repaired |
| voc-s2-m08-09 explanation.2 | SMALL | note name without its article reads as the article 'la'; the lesson writes 'il la' elsewhere | repaired |
| voc-s2-m08-09 commonErrors.2.error | SMALL | 'alto' reads as 'la is a high note', which it is; sharp is 'crescente' (15.15), the counterpart of 'calante' (19.18) | repaired |
| voc-s2-m08-10 commonErrors.1.error | SMALL | missing article and wrong gender ('il la' elsewhere); sharp is 'crescente' | repaired |
| voc-s2-m08-03 explanation.3 | SMALL | 'your easy f' is 'il tuo f comodo' in lessons 15, 19 and 20 | repaired |
| voc-s4-m15-06 explanation.2 | SMALL | top do is 'do acuto' in 22.03, 22.16 and 22.19 | repaired |
| voc-s4-m15-06 commonErrors.2.error | SMALL | top do is 'do acuto' in 22.03, 22.16 and 22.19; 'alto ... basso' also contradicts itself | repaired |
| pno-s2-m09-07 commonErrors.1.error | SMALL | 'Correct note, but late' is 'Nota corretta, ma in ritardo' in 01.15 | repaired |
| pno-s3-m10-05 practice.task | SMALL | calque of 'play the right hand'; Italian needs 'con' (as in 28.09) | repaired |
| pno-s3-m10-05 adaptation | SMALL | same calque: 'play each hand' | repaired |

### es-419

Lessons: gtr-s3-m13-07, gtr-s1-m01-05, gtr-s3-m14-04, gtr-s2-m06-05, gtr-s1-m01-13, gtr-s3-m13-13, gtr-s4-m18-04, gtr-s4-m15-05, gtr-s4-m16-06, gtr-s2-m07-07, gtr-s2-m07-08, ear-s2-m07-04, ear-s2-m08-06, ear-s1-m04-03, voc-s4-m16-08, voc-s3-m11-05, voc-s4-m15-14, voc-s2-m09-10, voc-s2-m07-02, voc-s4-m17-05, voc-s2-m06-10, voc-s2-m07-06, voc-s2-m09-11, voc-s4-m19-14, pno-s2-m09-01, pno-s3-m14-15, pno-s3-m11-04, pno-s3-m10-09, pno-s3-m11-09, pno-s3-m13-06.

| Place | Class | What was wrong | Result |
|---|---|---|---|
| gtr-s2-m07-08 explanation.3 | SMALL | Before a masculine noun the ordinal is 'primer', abbreviated 1.er, not 1.º | repaired |
| gtr-s2-m07-08 commonErrors.1.fix | SMALL | Before a masculine noun the ordinal is 'primer', abbreviated 1.er, not 1.º | repaired |
| gtr-s2-m07-08 commonErrors.2.fix | SMALL | Before a masculine noun the ordinal is 'primer', abbreviated 1.er, not 1.º | repaired |
| voc-s3-m11-05 explanation.6 | SMALL | 'quebradura' means a fracture or hernia, not a voice crack; the same text and the rest of the app say 'quiebre' | repaired |
| voc-s3-m11-05 commonErrors.1.fix | SMALL | Gender: the lesson treats “nei” as masculine everywhere else (un “nei” ligero) | repaired |
| voc-s4-m17-05 selfCheck.1 | SMALL | Two words for one thing: the run is 'carrera' in the title and all other texts of this lesson | repaired |
| voc-s2-m06-10 commonErrors.1.error | SMALL | 'un semitono alta' is ungrammatical without 'más'; the same error line in 07.15 says 'un semitono más aguda' | repaired |
| voc-s4-m19-14 practice.task | SMALL, source | The English says 'the whole lesson' for the piece that is sung; every other text here calls it the vocalise, and a lesson cannot be sung. English should read 'the whole vocalise' | repaired in the English and Turkish and in every language |

### pt-BR

Lessons: gtr-s1-m04-06, gtr-s1-test, gtr-s3-m12-10, gtr-s2-m09-12, gtr-s1-m01-11, gtr-s4-m17-12, gtr-s2-m09-13, gtr-s1-m03-03, gtr-s1-m04-10, gtr-s2-m05-08, gtr-s1-m01-01, ear-s2-m08-07, ear-s2-m08-03, ear-s2-m05-07, voc-s2-m08-07, voc-s1-m02-12, voc-s2-m07-05, voc-s1-m04-02, voc-s3-m11-02, voc-s4-m18-05, voc-s4-m19-16, voc-s4-m19-07, voc-s4-m16-11, voc-s3-m12-09, pno-s2-m06-11, pno-s2-m07-04, pno-s2-m06-09, pno-s2-m05-07, pno-s3-m11-04, pno-s1-m01-08.

| Place | Class | What was wrong | Result |
|---|---|---|---|
| gtr-s3-m12-10 explanation.4 | SMALL | guitar bridge is "cavalete" in the parts lesson (11.04) and most of the app; "ponte" is a second word for the same part | repaired |
| voc-s1-m04-02 commonErrors.2.error | SMALL | "um semitom baixo" is not good Portuguese; the same error line elsewhere says "um semitom abaixo" (07.11, 24.12) | repaired |
| voc-s4-m16-11 commonErrors.1.error | SMALL | "um semitom alto" is not good Portuguese; the same error line elsewhere says "um semitom acima" (05.10) | repaired |
| pno-s2-m06-09 explanation.3 | SMALL | "passa pelos critérios" reads as "goes through the criteria"; the app says a lesson "é aprovada" | repaired |

### pl

Lessons: gtr-s2-m05-13, gtr-s2-m05-12, gtr-s2-m05-09, gtr-s3-m14-11, gtr-s1-m02-01, gtr-s2-m06-03, gtr-s4-m16-09, gtr-s3-m14-08, gtr-s2-m08-03, gtr-s3-m13-10, gtr-s1-m02-09, ear-s2-m08-01, ear-s2-m07-07, ear-s2-m05-08, voc-s3-m11-03, voc-s4-m17-03, voc-s3-m12-02, voc-s2-m08-04, voc-s4-m16-11, voc-s2-m07-01, voc-s2-m05-01, voc-s4-m16-10, voc-s3-m12-04, voc-s4-m17-06, pno-s2-m09-05, pno-s2-m05-05, pno-s2-m07-06, pno-s2-m07-01, pno-s3-m10-08, pno-s3-m12-01.

| Place | Class | What was wrong | Result |
|---|---|---|---|
| gtr-s2-m05-12 explanation.4 | SMALL | 'setback' became 'going back', so the text says: go back one step, this is not going back | repaired |
| gtr-s3-m14-11 explanation.4 | SMALL | literal 'names'; a Polish ending does not 'nazywa' a chord and a beat, it 'określa' them | repaired |
| gtr-s3-m14-08 title | SMALL | chart is 'plan' in lessons 01 and 03, in the app's 'Plan akordów' and in the mastery line of this same lesson; 'schemat' is also the fretboard diagram | repaired |
| gtr-s3-m14-08 goal | SMALL | chart is 'plan' in lessons 01 and 03, in the app's 'Plan akordów' and in the mastery line of this same lesson; 'schemat' is also the fretboard diagram | repaired |
| gtr-s3-m14-08 explanation.4 | SMALL | chart is 'plan' in lessons 01 and 03, in the app's 'Plan akordów' and in the mastery line of this same lesson; 'schemat' is also the fretboard diagram | repaired |
| gtr-s3-m14-08 explanation.5 | SMALL | chart is 'plan' in lessons 01 and 03, in the app's 'Plan akordów' and in the mastery line of this same lesson; 'schemat' is also the fretboard diagram | repaired |
| gtr-s3-m14-08 referenceAudio.brief | SMALL | chart is 'plan' in lessons 01 and 03, in the app's 'Plan akordów' and in the mastery line of this same lesson; 'schemat' is also the fretboard diagram | repaired |
| gtr-s3-m14-08 practice.task | SMALL | chart is 'plan' in lessons 01 and 03, in the app's 'Plan akordów' and in the mastery line of this same lesson; 'schemat' is also the fretboard diagram | repaired |
| gtr-s3-m14-08 selfCheck.2 | SMALL | chart is 'plan' in lessons 01 and 03, in the app's 'Plan akordów' and in the mastery line of this same lesson; 'schemat' is also the fretboard diagram | repaired |
| gtr-s3-m14-08 commonErrors.3.fix | SMALL | chart is 'plan' in lessons 01 and 03, in the app's 'Plan akordów' and in the mastery line of this same lesson; 'schemat' is also the fretboard diagram | repaired |
| gtr-s3-m14-08 adaptation | SMALL | chart is 'plan' in lessons 01 and 03, in the app's 'Plan akordów' and in the mastery line of this same lesson; 'schemat' is also the fretboard diagram | repaired |
| voc-s3-m12-02 explanation.4 | SMALL | 'sounds in the shadow above it' is a literal rendering that makes no sense in Polish | repaired |
| voc-s4-m16-10 explanation.4 | SMALL | wrong collocation: 'stawiać myśl' is not Polish | repaired |
| voc-s3-m12-04 commonErrors.1.error | SMALL | same error label is 'o półton za nisko' in 23.13 and 'o półton za wysoko' in 17.12, 19.14 and nearly the whole app | repaired |

### id

Lessons: gtr-s4-m19a-07, gtr-s2-m05-01, gtr-s4-m16-06, gtr-s4-m17-04, gtr-s3-m11-08, gtr-s3-m13-07, gtr-s4-m17-02, gtr-s3-m13-12, gtr-s3-m10-06, gtr-s4-m18-12, gtr-s2-m07-02, ear-s2-m08-07, ear-s2-m07-09, ear-s2-m06-04, voc-s3-m13-09, voc-s3-m14-01, voc-s4-m16-07, voc-s3-m12-12, voc-s4-m16-04, voc-s3-m14-11, voc-s2-m06-10, voc-s2-m08-05, voc-s4-m16-05, voc-s3-m10-05, pno-s3-m14-15, pno-s2-m08-10, pno-s3-m12-03, pno-s1-m04-05, pno-s3-m13-01, pno-s3-m10-04.

| Place | Class | What was wrong | Result |
|---|---|---|---|
| gtr-s4-m19a-07 explanation.4 | SMALL | 'Both notes count' means both matter; 'dihitung' reads as 'are counted' | repaired |
| gtr-s4-m17-04 commonErrors.1.error | SMALL | same error label says 'setengah nada' in 01.15, 18.13, 21.12, 23.12; two words for one thing | repaired |
| gtr-s3-m10-06 explanation.1 | SMALL | 'low' here is volume; 'nada rendah' means low pitch in Indonesian | repaired |
| ear-s2-m06-04 commonErrors.2.error | SMALL | 'semiton' here, 'setengah nada' in the fix right below and in other lessons | repaired |
| voc-s4-m16-04 goal | SMALL | 'one after another' in one run; 'satu per satu' means one at a time, which is the easier version in 19.15 | repaired |
| voc-s4-m16-04 practice.task | SMALL | same as 19.02: the task is one continuous run, 19.15 uses 'satu per satu' for one at a time | repaired |
| voc-s4-m16-04 commonErrors.1.fix | SMALL | the reference audio is 'acuan' everywhere else in these lessons | repaired |
| voc-s2-m08-05 title | SMALL | the lesson's own term is 'jendela napas' (22.04, 22.06, 22.08) | repaired |
| voc-s2-m08-05 selfCheck.2 | SMALL, source | English says nearly the same as 22.11 (breathed in the rests); the check on not holding the breath (22.07) is missing. EN could be: I did not hold my breath on the long notes. | repaired in the English and Turkish and in every language |
| pno-s2-m08-10 commonErrors.2.fix | MEANING, source | The first sentence describes the mistake but reads as a fact about the piece, and contradicts the next sentence (right hand on two). EN could be: In bars 1 and 3 your right hand came in too early, together with the bass. | repaired in the English and Turkish and in every language |
| pno-s3-m12-03 commonErrors.1.error | MEANING, source | A pedal held down cannot make a wrong note one white key too low: the fix 27.14 is about blur, and 27.03 says the microphone does not judge and the pedal is not measured. EN could be: Correct, but the old note still sounds over the new one. | repaired in the English and Turkish and in every language |
| pno-s3-m10-04 commonErrors.1.error | SMALL | same error label says 'setengah nada' in the other lessons | repaired |

### hi

Lessons: gtr-s1-m02-12, gtr-s2-m08-06, gtr-s4-m18-09, gtr-s4-m19b-04, gtr-s2-m08-03, gtr-s4-m19b-17, gtr-s2-m07-08, gtr-s3-m11-08, gtr-s4-test-b, gtr-s1-m02-11, gtr-s4-m19a-02, ear-s1-m04-03, ear-s1-m03-06, ear-s1-m01-03, voc-s4-m18-08, voc-s4-m16-09, voc-s4-m15-12, voc-s4-m19-17, voc-s2-m05-09, voc-s4-m17-04, voc-s3-m14-04, voc-s1-m03-10, voc-s4-m17-09, voc-s1-m02-02, pno-s2-m07-01, pno-s3-m10-01, pno-s1-m04-02, pno-s3-m10-03, pno-s3-m13-09, pno-s2-m08-02.

| Place | Class | What was wrong | Result |
|---|---|---|---|
| gtr-s2-m08-06 explanation.2 | SMALL | Forearm has two words in these lessons: अग्रबाँह here, अग्रबाहु in 26.08 and in most of the app. | repaired |
| gtr-s2-m08-06 commonErrors.2.fix | SMALL | Same word for forearm as in 26.08 and most of the app. | repaired |
| gtr-s4-test-b commonErrors.1.fix | MEANING, source | The index barre does not sound string 2 in an A-shape: finger 4, or finger 3 laid flat, frets it (so the A-shape lessons teach, x-1-3-3-3-1). The text sends the learner to the wrong finger. English could be: In the A-shape, finger 4 or a flat finger 3 frets string 2. It is not pressing string 2 fully, or a neighbouring finger is muting it. Redo the A-shape checkpoint. | repaired in the English and Turkish and in every language |
| voc-s4-m19-17 commonErrors.2.fix | SMALL | 'Count inside' translated word for word; Hindi says मन में गिनें, as the app does elsewhere (10 times). | repaired |
| voc-s2-m05-09 adaptation | SMALL | Hyphen only here; the lesson writes लिप ट्रिल everywhere else. | repaired |
| voc-s4-m17-04 explanation.2 | SMALL | 'The run' became धुन (tune); the lesson calls it रन everywhere else. | repaired |
| voc-s4-m17-04 practice.task | SMALL | '1 पर दो क्लिक तक उतरें' says to keep landing for two clicks; काउंट-इन and स्वर stand for शुरुआती गिनती and नोट used in the rest of the lesson. | repaired |
| voc-s3-m14-04 selfCheck.1 | SMALL | 'Easy volume' is सहज आवाज़ in the rest of the lesson. | repaired |
| voc-s3-m14-04 selfCheck.2 | SMALL | Plural 'accents' became one note; 'गला आसान' is not natural Hindi. | repaired |
| voc-s3-m14-04 selfCheck.3 | SMALL, source | This lesson has no loudness steps; the line belongs to the lesson with steps (voc-s2-m08-03), so 'top step' points to nothing here. English could be: The accented notes were no louder than easy speech. | repaired in the English and Turkish and in every language |
| voc-s4-m17-09 practice.pass.text | MEANING, source | Contradicts 23.07 ('nothing is scored here'): the lesson has no note sequence to score, yet the pass text asks for Level 4 pitch accuracy. English could be: The six main notes sound in tune to your own ear; each grace note shows on the pitch line as a short step into its main note. | repaired in the English and Turkish and in every language |
| voc-s1-m02-02 commonErrors.1.fix | SMALL | Arm's length has two phrases; हाथ भर can also be read as a cubit (about 45 cm). The app mostly says बाँह की दूरी, as in 29.15. | repaired |
| pno-s3-m13-09 explanation.2 | SMALL | The last sentence has no subject and its feminine verb does not fit the यह before it. | repaired |
| pno-s2-m08-02 explanation.2 | SMALL | 'हाथ बजता है' says the hand sounds; the hand plays: बजाता है. | repaired |
| pno-s2-m08-02 selfCheck.1 | SMALL | Grammar: with चलते समय the subject needs the oblique form and के. | repaired |

### ja

Lessons: gtr-s3-m13-12, gtr-s1-m03-04, gtr-s2-m05-04, gtr-s2-m09-05, gtr-s1-m01-13, gtr-s3-m12-04, gtr-s4-m19a-15, gtr-s2-m06-05, gtr-s2-m06-02, gtr-s2-m05-06, gtr-s2-m06-03, ear-s2-m06-09, ear-s1-m02-03, ear-s2-m05-08, voc-s3-m14-04, voc-s4-m19-16, voc-s4-m15-06, voc-s4-m16-09, voc-s1-m01-09, voc-s4-m16-11, voc-s3-m14-05, voc-s2-m07-02, voc-s4-m16-02, voc-s4-m15-10, pno-s2-m05-12, pno-s3-m14-15, pno-s3-m10-01, pno-s2-m07-11, pno-s2-m05-07, pno-s1-m04-01.

| Place | Class | What was wrong | Result |
|---|---|---|---|
| gtr-s1-m03-04 selfCheck.3 | SMALL | 'Reference' is お手本 on the app's own label and in 19.13; 基準と一致 means 'met the standard', a second word for the same thing. | repaired |
| gtr-s2-m06-05 selfCheck.3 | SMALL | 'Reference' is お手本 on the app's own label and in 19.13; 基準と一致 means 'met the standard', a second word for the same thing. | repaired |
| voc-s4-m19-16 selfCheck.3 | SMALL | 'Reference' is お手本 on the app's own label and in 19.13; 基準と一致 means 'met the standard', a second word for the same thing. Also 'my singing' became 'my line'. | repaired |
| ear-s2-m06-09 practice.task | SMALL, source | SOURCE: the app's words on screen are 'Your answer / Expected' (ja: あなたの答え / 想定, button 想定の答えを再生; lib/app/drill/drill_copy.dart), not 'correct'. English should say “expected”. | repaired in the English and Turkish and in every language |
| ear-s2-m05-08 practice.task | SMALL, source | SOURCE: the app's words on screen are 'Your answer / Expected' (ja: あなたの答え / 想定, button 想定の答えを再生; lib/app/drill/drill_copy.dart), not 'correct'. English should say “expected”. | repaired in the English and Turkish and in every language |
| voc-s3-m14-04 practice.pass.text | SMALL | Plain-form sentence next to です/ます; the other pass lines end in こと (02.09, 11.10). | repaired |
| voc-s3-m14-04 selfCheck.3 | SMALL | 最上段 is the top shelf or top row, not the highest scale step; a reader stops. | repaired |
| voc-s4-m15-06 explanation.2 | SMALL | 'Top do' is 上のド in this lesson and in most of the app; 高いド is a second word for the same note. | repaired |
| voc-s4-m15-06 commonErrors.2.error | SMALL | 'Top do' is 上のド in this lesson and in most of the app; 高いド is a second word for the same note. | repaired |
| voc-s4-m16-11 commonErrors.2.fix | SMALL | 'Top do' is 上のド in most of the app and in the other lessons here (17.03, 24.04); 高いド is a second word. | repaired |
| voc-s4-m16-09 practice.pass.text | SMALL | 拍でレベル4のタイミング is a word-for-word fragment that does not say what must happen. | repaired |
| voc-s4-m16-09 selfCheck.1 | SMALL | 長い・短いに is not grammatical (adjectives before に), and the same lesson says 長-短 in 18.04. | repaired |
| voc-s4-m16-11 explanation.5 | SMALL | The lesson named here is called 八分音符のスウィング; the text turns the words round, so it is not recognisable as a title. 長く・短くと is also ungrammatical. | repaired |

### ko

Lessons: gtr-s3-m10-08, gtr-s1-m01-09, gtr-s4-m19b-06, gtr-s3-m11-07, gtr-s2-m08-10, gtr-s1-m03-02, gtr-s2-m06-03, gtr-s4-m19b-05, gtr-s1-m02-08, gtr-s2-m09-01, gtr-s4-m19a-16, ear-s2-m06-03, ear-s2-m07-04, ear-s2-m06-07, voc-s2-m06-10, voc-s3-m13-04, voc-s3-m14-03, voc-s3-m10-09, voc-s4-m16-08, voc-s4-m15-03, voc-s2-m09-04, voc-s4-m17-05, voc-s4-m16-09, voc-s3-m10-05, pno-s2-m07-03, pno-s3-m14-02, pno-s3-m14-08, pno-s2-m05-11, pno-s2-m09-06, pno-s3-m13-09.

| Place | Class | What was wrong | Result |
|---|---|---|---|
| gtr-s3-m10-08 goal | MEANING, source | 'open chords' here means unmuted power chords; in the app 개방 코드 is the fixed term for open-position chords, which A5/G5/C5/D5 of this riff (3-5, x-3-5, x-5-7) are not. The English has the same ambiguity. | repaired in the English and Turkish and in every language |
| gtr-s3-m10-08 explanation.2 | MEANING, source | Same: the learner is told to play open-position chords; the chords are power chords played without the palm mute. The English 'open chords' has the same ambiguity. | repaired in the English and Turkish and in every language |
| gtr-s4-m19b-06 goal | SMALL | '벤딩 8번에서' reads as 'at bend number 8'; the English is a count of 8 bends. | repaired |
| gtr-s4-m19b-05 goal | SMALL | '벤딩 8번에서' reads as 'at bend number 8'; the English is a count of 8 bends. | repaired |
| gtr-s4-m19b-05 explanation.1 | MEANING | '프렛 위로' is used elsewhere in the app for moving up to a higher fret, so this reads as sliding up the neck; the string is pushed sideways across the fret. | repaired |
| gtr-s4-m19b-05 explanation.5 | MEANING | '원래 프렛' (the original fret) can be taken as the fret the bend started from; the English is the second note's own fret, one higher. | repaired |
| gtr-s2-m09-01 referenceAudio.brief | SMALL | Wrong particle: the lessons read 3 as 삼 everywhere else (A3을, G3을, E3을). | repaired |
| gtr-s4-m19a-16 explanation.5 | SMALL | '혼자' means a person alone; '멜로디만 혼자' is unnatural and doubled. | repaired |
| gtr-s4-m19a-16 practice.task | MEANING | 'play it alone' became 'play by yourself'; that only the melody is played in the measured run, without bass, is lost. | repaired |
| ear-s2-m06-03 title | SMALL | M2 and M3 lost their quality; the lesson treats the minor third as an error. | repaired |
| voc-s3-m14-03 explanation.3 | SMALL | 'arrives on do for two beats' is not possible Korean; the note is held for two beats. | repaired |
| voc-s3-m10-09 explanation.3 | SMALL | '작은 회차' reads as a small round; the lesson calls the soft round 여린 (18.12). | repaired |
| voc-s3-m10-09 explanation.4 | SMALL | Two words for 'round' in one lesson: 회차 in 18.04, 18.05, 18.07, 18.10-18.12 and 18.14, 라운드 here. | repaired |
| voc-s3-m10-09 selfCheck.3 | SMALL | Two words for 'round' in one lesson: 회차 in 18.04, 18.05, 18.07, 18.10-18.12 and 18.14, 라운드 here. | repaired |
| voc-s3-m10-09 commonErrors.1.fix | SMALL | Two words for 'round' in one lesson: 회차 in 18.04, 18.05, 18.07, 18.10-18.12 and 18.14, 라운드 here. | repaired |
| voc-s3-m10-09 commonErrors.2.error | SMALL | Two words for 'round' in one lesson: 회차 in 18.04, 18.05, 18.07, 18.10-18.12 and 18.14, 라운드 here. | repaired |
| voc-s4-m16-08 explanation.2 | SMALL | The other texts of the lesson say 음 풀 (19.09-19.11), but the line that defines the pool never uses the word, so the reader does not know what it is. | repaired |
| voc-s4-m16-08 explanation.4 | SMALL | '계획을 하다' means to make a plan; the English is to follow this one. | repaired |
| voc-s4-m16-08 referenceAudio.brief | SMALL | Key note (으뜸음) mixed with the tonic chord. | repaired |
| voc-s2-m09-04 selfCheck.2 | SMALL | 'slip' is a mistake, not a sliding pitch; elsewhere the app says 실수한 뒤에도. | repaired |
| voc-s2-m09-04 commonErrors.2.fix | SMALL | 'syllables' became solfège names, but the task is sung on 'la'. | repaired |
| voc-s4-m17-05 commonErrors.3.error | SMALL | Reads 'not heard: notes that are heard separately', which contradicts itself. | repaired |
| voc-s4-m16-09 practice.task | SMALL | The syllables are written 두-바 in the rest of the lesson and doo-ba in the English. | repaired |
| pno-s2-m09-06 explanation.5 | SMALL | In this lesson 칸 is the space between staff lines (29.03), so stepping by 칸 can be read as skipping a note; the step is one note. | repaired |
| pno-s2-m09-06 selfCheck.2 | SMALL | In this lesson 칸 is the space between staff lines (29.03), so stepping by 칸 can be read as skipping a note; the step is one note. | repaired |
| pno-s2-m09-06 commonErrors.1.fix | SMALL | In this lesson 칸 is the space between staff lines (29.03), so stepping by 칸 can be read as skipping a note; the step is one note. From C4 two notes down is A3, but only one 칸 lies between the two ledger lines. | repaired |

### zh-Hans

Lessons: gtr-s2-m07-12, gtr-s4-m15-06, gtr-s2-m08-03, gtr-s2-m07-05, gtr-s3-m14-04, gtr-s3-m13-10, gtr-s1-m02-09, gtr-s4-m17-03, gtr-s2-m08-04, gtr-s4-m17-09, gtr-s3-m13-02, ear-s2-m05-06, ear-s2-m05-07, ear-s2-m06-02, voc-s3-m11-04, voc-s1-test, voc-s1-m02-09, voc-s1-m03-08, voc-s3-m11-05, voc-s2-m05-01, voc-s1-m04-06, voc-s4-m15-05, voc-s2-m09-04, voc-s4-m19-10, pno-s3-m12-07, pno-s1-m01-07, pno-s3-m10-07, pno-s2-m08-02, pno-s2-m08-12, pno-s2-m09-06.

| Place | Class | What was wrong | Result |
|---|---|---|---|
| gtr-s3-m13-10 adaptation | MEANING | "大拍上下扫" reads as "strum up and down"; the English says only down strums | repaired |
| voc-s3-m11-04 explanation.5 | MEANING, source | SOURCE: this lesson is a scale, it has no slides; "no more slides today" lets the learner go on with the scale after a second crack | repaired in the English and Turkish and in every language |
| voc-s1-test referenceAudio.brief | MEANING, source | SOURCE: "Headphones recommended" contradicts the app, which says to sing without headphones because it follows only the phone's own microphone; 16.15 in this same lesson says sing without headphones | refused: the line speaks of listening to the sample and stands on no screen; the shown texts say to sing without headphones |
| voc-s1-m04-06 referenceAudio.brief | MEANING, source | SOURCE: "Headphones recommended" contradicts the app, which says to sing without headphones because it follows only the phone's own microphone | refused: as 16.09 |
| voc-s4-m19-10 referenceAudio.brief | MEANING, source | SOURCE: "Headphones recommended" contradicts the app, which says to sing without headphones because it follows only the phone's own microphone | refused: as 16.09 |
| gtr-s2-m08-03 explanation.1 | SMALL | the characters 上下/上上 run together: "on" + "down/up" is misread as "up-down", the reader has to stop | repaired |
| gtr-s2-m08-03 adaptation | SMALL | the characters 上下/上上 run together: "on" + "down/up" is misread as "up-down", the reader has to stop | repaired |
| gtr-s3-m13-10 explanation.4 | SMALL | the characters 上下/上上 run together: "on" + "down/up" is misread as "up-down", the reader has to stop | repaired |
| gtr-s3-m14-04 explanation.4 | SMALL | two words for partial barre; the lesson it points to is titled 部分横按 | refused: the lesson and eight other places use the other word; the single odd title was changed instead |
| gtr-s3-m13-02 practice.pass.text | SMALL | the label "Level N" is 第 N 级 in the other lessons | repaired |
| voc-s4-m19-10 goal | SMALL | a Concone "lesson" is a piece; 课 reads as a class session, and the title and other lines say 练习曲 | repaired |
| voc-s4-m19-10 explanation.1 | SMALL | a Concone "lesson" is a piece; 课 reads as a class session, and the title and other lines say 练习曲 | repaired |
| voc-s4-m19-10 explanation.2 | SMALL | a Concone "lesson" is a piece; 课 reads as a class session, and the title and other lines say 练习曲 | repaired |
| voc-s4-m19-10 explanation.3 | SMALL | a Concone "lesson" is a piece; 课 reads as a class session, and the title and other lines say 练习曲 | repaired |
| voc-s4-m19-10 explanation.5 | SMALL | a Concone "lesson" is a piece; 课 reads as a class session, and the title and other lines say 练习曲 | repaired |
| voc-s4-m19-10 practice.task | SMALL | a Concone "lesson" is a piece; 课 reads as a class session, and the title and other lines say 练习曲 | repaired |
| voc-s4-m19-10 adaptation | SMALL | a Concone "lesson" is a piece; 课 reads as a class session, and the title and other lines say 练习曲 | repaired |

### ar

Lessons: gtr-s3-m14-13, gtr-s3-m11-01, gtr-s3-m11-11, gtr-s1-m02-11, gtr-s2-m08-13, gtr-s1-m04-07, gtr-s2-m09-07, gtr-s2-test, gtr-s4-m18-05, gtr-s1-m04-03, gtr-s4-m15-12, ear-s1-m02-09, ear-s2-m08-03, ear-s2-m06-08, voc-s3-m10-12, voc-s3-m13-05, voc-s4-m15-08, voc-s3-m12-04, voc-s4-m18-03, voc-s3-m14-09, voc-s2-m07-11, voc-s1-m01-03, voc-s3-m13-07, voc-s2-m09-07, pno-s1-m02-10, pno-s1-m01-05, pno-s2-m06-09, pno-s1-m03-10, pno-s3-m13-07, pno-s3-m11-11.

| Place | Class | What was wrong | Result |
|---|---|---|---|
| gtr-s1-m04-03 referenceAudio.brief | SMALL | verb must be feminine to agree with الريشة | repaired |
| voc-s3-m10-12 referenceAudio.brief | SMALL | two words for one thing: headphones is "سماعات الرأس" in these lessons and mostly in the app; bare "السماعات" also means loudspeakers | repaired |
| voc-s4-m15-08 selfCheck.3 | SMALL | ذقن is masculine, and the app treats it so elsewhere (أبقِ ذقنك مستوياً) | repaired |
| voc-s4-m18-03 explanation.1 | SMALL | two words for one thing: headphones is "سماعات الرأس" in these lessons and mostly in the app; bare "السماعات" also means loudspeakers | repaired |
| voc-s4-m18-03 referenceAudio.brief | SMALL | two words for one thing: headphones is "سماعات الرأس" in these lessons and mostly in the app; bare "السماعات" also means loudspeakers | repaired |
| voc-s3-m14-09 explanation.5 | SMALL | "it" is the lesson (الدرس, masculine); the feminine pronoun has nothing to refer to | repaired |
| voc-s2-m07-11 referenceAudio.brief | SMALL | two words for one thing: headphones is "سماعات الرأس" in these lessons and mostly in the app; bare "السماعات" also means loudspeakers | repaired |
| voc-s2-m09-07 explanation.4 | SMALL | left-over Latin letter: the syllable is written «لا» here, and the app writes بحرف «ل» elsewhere | repaired |
| pno-s1-m03-10 explanation.4 | SMALL | subject is dual (المازورتان 7–8), verb must be dual | repaired |
