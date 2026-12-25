# Rule of round 3 of the language sample (O2-095)

Written 2026-12-25, before anything of round 3 was drawn or read. This is the third and last draw. The result stands as it falls: no limit is moved, no lesson is exchanged, there is no fourth draw. Every rule is the one of round 2; where round 2 left something open, the stricter reading is taken and marked **(stricter)**.

## Draw
- **Texts:** app main `933beeb950d4d655cab2c31069c0bdc931f1d000`, which holds all repairs made after round 2.
- **Frame:** every lesson file in `content/v1/{gtr,ear,voc,pno}/`: 745 files (274 guitar, 71 ear, 240 voice, 160 piano). The checkpoint tests of a level are lessons too. Voice and piano are drawn although they are closed for users.
- **Seed:** the key of language T and lesson L is sha256 of `O2-095|round 3|T|L`. In each course the lessons are sorted by key and the first ones are taken.
- **Script:** `draw.py`, unchanged since round 1, SHA-256 `9b89242f403d3b5378b56ed43c86d373fa30d7cb9186f913df74b6e7641a68a6`, called once as `draw.py 3` for all 14 languages.
- **Size:** 30 lessons in each of the 14 languages: 11 guitar, 3 ear, 10 voice, 6 piano (in proportion to the course size, largest remainder).
- **Left out:** in each language the 60 lessons it drew in rounds 1 and 2. No lesson was drawn twice in these rounds, so in every language **685 remain: 252 guitar, 65 ear, 220 voice, 148 piano.** That is far more than the 30 needed.
- **Do the remaining ones differ in kind?** Not by level: every level of every course is still there in every language, and 11 to 14 of the 14 checkpoint tests. One difference is said openly: the lessons left out are the ones whose faults were found by a sample; the remaining ones were read and repaired in the full reading of all lessons, and by the search for the faults of rounds 1 and 2, but no sample reader has seen them. Some sentences stand in several lessons, so a drawn lesson can hold a text that was read in an earlier round; it counts as in round 2, and the record says how many there are.

## Reading
- **Readers:** one fresh reading session of ours per language, which wrote and repaired nothing in these texts. **(stricter)** It gets only its sheet and its brief, and is told not to open the findings or records of earlier rounds. No outside person takes part.
- **Unit:** one text of a drawn lesson (one English and Turkish pair) in the language. A text that stands in two drawn lessons counts once. Texts that no screen shows (`referenceAudio.brief`, some pass lines) count too, as in round 2.
- **MEANING fault, limit 0:** a learner who follows the text does or believes something else than the lesson means: negation, number, string, fret, finger, hand, note, chord, direction, order, speed, who listens or measures, what passes, a safety instruction left out or turned round. Also: the English itself is musically false or says something impossible.
- **SMALL fault, limit 2 %:** grammar, spelling, wrong form of address, two words for one thing, left-over English, unnatural to the point that a reader stops. Not taste. **(stricter)** A text without any translation counts as at least one SMALL fault.
- **Between the classes (stricter):** when it is open whether a fault is MEANING or SMALL, it is MEANING.
- **Percentage:** number of SMALL findings divided by the number of different texts in the sheet of that language, not by lessons or words. Two findings in one text count twice. The comparison uses the exact number, not the rounded one; exactly 2 % is inside.
- **One reading (stricter):** the first complete reading of a sheet counts. It is not repeated to get another result. If a session breaks off, a new one reads the whole sheet and the findings of both are counted.

## Faults that stand in the English
- As in round 2: a fault that stands in the English and went into the languages is counted in every language whose reader reports it, in its class, and is shown as "from the source".
- **(stricter)** Round 2 did not say what happens when the same text also stands in the sheet of a language whose reader did not report it. In round 3 such a fault counts there too ("carried in"). The record shows both numbers; inside or over is decided with the carried-in faults included.

## Disputed findings
- The session that leads the round compares every finding with its lesson and the code. It may dispute a finding; it may not strike one out.
- A disputed finding goes to a second fresh reader of ours who sees only the lesson as it stands in the sheet and the finding, and is not told who disputes it or why. The second reader's word decides whether the text is repaired or the finding is refused.
- **(stricter, as round 2 did in practice)** A refused finding stays counted in the table. Inside or over is decided with refused findings included. The record names each refused finding and its reason, and also gives the number without them, for information only.

## Afterwards
- Every finding is repaired or refused with a reason, on a new branch.
- A language is **inside** only with 0 MEANING and at most 2 % SMALL, counted as above. Otherwise it is **over**, and the record says so plainly.
- For a language that is over: the KIND of each fault is named, searched through all lessons of the language by script and by a reader, and repaired; what was searched, how, the hits and the repairs go into the record. That search does not turn "over" into "inside".
- The record says: our own readers, no outside person took part. No quality is claimed beyond the numbers.
