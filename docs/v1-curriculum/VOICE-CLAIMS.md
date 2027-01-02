# What the voice course claims, and where each claim comes from

Written 2026-12-23 by an AI session (Claude, O2-156). No singer, teacher, speech therapist or doctor read, checked or approved this list or the lessons, and no text may say so. The translations were made and compared by AI sessions; no native speaker has checked them.

`test/voice_claims_test.dart` reads the table at the end: a sentence of the voice course that speaks of health, breath, a measured value or something the app does must stand there word for word. A new or changed one is red until its kind is written here. The test also keeps the forbidden kinds below out of all 14 languages.

[S1] to [S30] are the sources of the safety note of O2-152, all opened and read on 2026-12-23; of [S2], [S10] and [S17] only the abstract. They are listed at the end.

## Said in the lessons, not in the app yet

Nothing. O2-158 built the drills, drones, chords, second voices, staff, marks, the parts of the tests and the words under the notes, or changed the text. The words come from the printed editions named in `docs/legal/voice-works.v1.json`, read on 2026-12-23.

## Kinds

| Kind | What it says | Where it comes from |
|---|---|---|
| H1 | A voice change longer than two weeks, or one that comes back: see a doctor | [S3] [S4] [S5]; [S2] gives four weeks, we take the shorter time |
| H2 | No singing with a hoarse or tired voice or when ill | [S1] [S7] |
| H3 | Do not whisper, do not clear the throat hard | [S5] [S6] [S16]; [S17] found that whispering is easier for some patients, so this is the careful side |
| H4 | 30 minutes of rest, 15 minutes between blocks, at most 10 minutes of singing | [S13] [S14] give 5 to 30 minutes of rest; the exact numbers, also "at most 15 minutes a day", are **our own cautious choice** |
| H5 | Dizzy or breathless: stop for today | [S27] [S28] [S29]; "for today" is **our own cautious choice** (the sources let people go on after a rest) |
| H6 | Pain, burning, a scratchy throat, growing effort, a tired voice: stop for today | [S4] [S21] [S22]; no source names "burning": that word and "for today" are **our own cautious choice**. Signs of fatigue are named as signs, not as an illness |
| H7 | Sip water when the mouth is dry | [S16] |
| H8 | Start with an easy warm-up in the middle of the range | [S6] [S8] [S9] [S20]. No text says that a warm-up prevents harm |
| H9 | A tight throat or a push: stop, or leave the note out | [S19] [S20] [S21]; how it is split into pause and stop is **our own cautious choice** |
| T1 | How to sing: loose throat, breath not held | **Our own teaching view.** It promises no effect on health |
| M1 | Which notes count and how near they must be | `lib/app/voice/voice_judge.dart`, `voice_task.dart` (`cents`) |
| M2 | The pitch line, the thin beat lines, the thick frame | `lib/app/voice/voice_line.dart` |
| M3 | The app picks the key, the first note and the range | `lib/app/voice/voice_key.dart`, `voice_range.dart` |
| M4 | The app plays a sample | `lib/app/voice/voice_session.dart` (`sample`), `voice_tone.dart` |
| M5 | What stands on the screen | `lib/app/voice/voice_task_screen.dart`, drills: `rust/src/drill/voice/` |
| M7 | Built-in microphone only, no headphones while measuring | `lib/app/voice/voice_tracker.dart` (route) |
| M8 | What the app does **not** measure or judge | the same files: there is no code for it |
| M9 | The camera hint for posture | camera lesson `voc-s1-m01-02` |
| O1 | A drone, a chord or a second voice sounds | `lib/app/voice/voice_backing.dart`, only with the microphone off; the click: `voice_tracker.dart`, `voice_session.dart`. |

## What was wrong and is gone

- **Vibrato.** No lesson of this course teaches or measures vibrato. Seven old texts said that the app could follow vibrato on the cello or explained why not for the voice; nothing showed them, and they are removed. The app has no code that measures the rate or width of a vibrato.
- **30 seconds.** There is no 30-second tone. One held note lasts at most 6 seconds and one breath at most 10 (our own cautious choice). "30 seconds" is left only as the time to read a new line in module s3-m13, our own choice.
- **Loudness.** The app does not measure loudness: every "+3 dB", "clearly louder" or "the app hears" for loudness became "judge by ear".
- **Steadiness.** The app takes the middle value of a note, not its spread. "Within a 25-cent spread" and similar became "with a flat pitch line".
- **Headphones.** The voice screen follows only the built-in microphone, so "wear headphones so that the app hears you" was wrong.
- **Every note.** The judge compares only some notes: low ones, and short ones of the middle range (`voiceProven` in `lib/app/voice/voice_judge.dart`). The start of a note is never judged. Where it cannot measure, the screen says so and the person marks the note. So no lesson says any more that the app checks "your notes", "each pitch" or the timing; the sentences say "the notes it can measure", and timing is judged by ear.
- **Accompaniment.** The sample plays the person's own line. "With the accompaniment" stands only where the app plays one (O1).
- **Screen.** A timer, a hidden line, printed accidentals, the first measurement next to the new one: none of them exists; the texts say so no more.

## How near the app can hear

On 727 sung notes of the free vocadito recordings (CC BY 4.0) the middle value of a note was off by about 3 cents for half of the notes, and by 26 to 32 cents for the worst 5 in 100. The limits 50 and 40 cents are wider than that; 35 and 30 are near it, and 25 cents (`voc-s1-m02-11`) is finer. Whether 25 to 35 stay is decided with the pilot (O2-157). These figures are from before the reader looked at a half and a third of the period (O2-157). No test with people was done.

## Forbidden kinds

Vibrato; decibels; a spread in cents; a "pitch meter"; headphones as a need for measuring; a wider range as a promise; "protects", "heals", "prevents", "strengthens" or "trains" the voice as an effect on health; pain, hoarseness or a tight throat as normal while learning; "checked by" a teacher or doctor.

Not shown to anybody, and so not in the table: `pass.text`, `commonErrors`, `adaptation` and `referenceAudio.brief`. They are notes for the author and still speak of things the app does not measure. The test is red if the lesson page or the voice screen starts to show them.

## Our own teaching view, not measured

"Soft notes tend to sink", "'ee' tends to rise", "when the voice grows louder, the pitch often creeps up" and similar lines are practice advice in our own words. No source is claimed for them, and they promise nothing about health.

## Every sentence

| Kind | Sentence | Lesson |
|---|---|---|
| H7 | A dry mouth only needs a sip of water first. | s1-m01-01 |
| H2 | If your voice is hoarse or tired, or you are ill, skip singing today. | s1-m01-01 |
| H6 | Stop singing at once, and for today, if you feel pain, burning, dizziness or breathlessness, if your throat feels scratchy, or if the effort keeps growing. | s1-m01-01 |
| H3 | Never force a high or low note, hold your breath, shout or whisper to finish a task. | s1-m01-01 |
| H4 | If a note only comes when you push, pause and rest your voice for 30 minutes. | s1-m01-01 |
| H1 | If a voice change lasts longer than two weeks or keeps coming back, see a doctor. | s1-m01-01 +2 |
| M8 | The app does not assess your voice. | s1-m01-01 +2 |
| M9 | Sets up a comfortable, supported posture and keeps it in camera view for 60 seconds. | s1-m01-02 |
| T1 | Never press or rub the throat to make a sound. | s1-m01-02 |
| M9 | The camera sees you from the waist up and checks only how upright your upper body is; knees and chin stay on your checklist. | s1-m01-02 |
| M9 | The camera asks for permission when this lesson starts. | s1-m01-02 |
| M9 | The camera gives no score. | s1-m01-02 |
| M9 | Stand in view of the camera for 60 seconds with an easy posture; follow any hint. | s1-m01-02 |
| H5 | If you feel dizzy, stop for today and breathe normally. | s1-m01-03 +2 |
| T1 | My neck and throat stayed loose. | s1-m01-03 |
| H5 | I felt no dizziness. | s1-m01-03 |
| M2 | The screen draws your pitch as a line. | s1-m01-04 |
| H9 | I sang without straining. | s1-m01-04 +176 |
| H9 | I spoke without straining. | s1-m02-02 |
| M2 | The screen draws your pitch as a curve. | s1-m01-05 |
| M1 | The app only counts your slides; look at the shape yourself: up first, then back down. | s1-m01-05 |
| T1 | Avoid a hard click in the throat at the start, and avoid a big puff of air before the tone. | s1-m01-06 |
| M5 | The thin upright lines on the screen mark the beats: look whether your tone begins at one. | s1-m01-06 |
| T1 | Each tone began without a click in my throat. | s1-m01-06 |
| H7 | Water, rest and when not to sing | s1-m01-07 |
| H7 | Keep water nearby and take a sip when your mouth feels dry. | s1-m01-07 |
| H4 | Split singing into blocks of at most 10 minutes, with at least 15 quiet minutes in between. | s1-m01-07 |
| H4 | Sing at most 15 minutes a day in total. | s1-m01-07 +1 |
| H3 | Whispering or hard throat clearing is not rest; swallow or take a sip of water instead. | s1-m01-07 +1 |
| H4 | If your throat felt tight or you pushed your voice, rest for 30 minutes. | s1-m01-07 +1 |
| H2 | Don't sing when you are hoarse or ill, or when your voice is tired. | s1-m01-07 +1 |
| H7 | Each shows a practice-day situation; choose what to do: sip water and go on, take a quiet break, or end for today. | s1-m01-07 |
| M5 | Microphone and room for singing | s1-m01-08 |
| M7 | Keep the microphone uncovered. | s1-m01-08 |
| M7 | First stay silent for a moment while the app listens to the room. | s1-m01-08 |
| M7 | Sing without headphones and without a Bluetooth microphone: the app follows only the phone's own microphone. | s1-m01-08 |
| H8 | Warm-up routine 1 | s1-m01-09 |
| H8 | Completes a 3-minute warm-up: gentle hums, lip-trill slides and a smooth 1-2-3-2-1. | s1-m01-09 |
| H8 | Warm up before each singing session. | s1-m01-09 +1 |
| H8 | Keep it short and easy; don't strain to make it perfect. | s1-m01-09 +1 |
| H4 | If your throat feels tight, stop and rest your voice for 30 minutes. | s1-m01-09 +15 |
| M8 | For the hums, the screen draws your pitch as a line; no exact note is checked. | s1-m02-01 |
| M8 | The app takes the middle value of all five, so one odd try does not matter. | s1-m02-02 |
| M3 | Until you find your comfortable range in a later lesson, the app uses this number to choose your starting notes. | s1-m02-02 |
| M1 | Match one note (±50 cents) | s1-m02-03 |
| M1 | Sings a note they hear in their own octave and holds it for 2 seconds within 50 cents. | s1-m02-03 |
| M5 | Start softly and hold the note steady for about two seconds so the microphone can read it. | s1-m02-03 +1 |
| M1 | Within 50 cents counts as the same note. | s1-m02-03 |
| M1 | A cent is a tiny step: 100 cents make a half step, the distance from one piano key to the very next one, black or white. | s1-m02-03 |
| M1 | Where it can measure, the app compares notes octave-folded: the same note in any octave counts as correct. | s1-m02-04 |
| M2 | Reading the pitch line | s1-m02-06 |
| M2 | While you sing, the screen draws your pitch as a line over the note. | s1-m02-06 |
| M1 | The app checks, where it can measure, whether you land on the note. | s1-m02-07 |
| M1 | Match one note (±35 cents) | s1-m02-08 |
| M1 | Matches single notes in their own octave within 35 cents. | s1-m02-08 |
| M1 | Same task as before, with a tighter target: within 35 cents instead of 50. | s1-m02-08 |
| M1 | 35 cents is about a third of a half step: a small gap. | s1-m02-08 |
| M1 | Holds a matched note steady for 2 seconds, with a flat pitch line. | s1-m02-09 |
| M1 | The app checks, where it can measure, which note you hold. | s1-m02-09 +1 |
| M3 | The app picks it in your comfortable range, so it need not be the note C. | s1-m02-10 |
| M1 | Match one note (±25 cents) | s1-m02-11 |
| M1 | Matches single notes in their own octave within 25 cents. | s1-m02-11 |
| M1 | Same task, with the tightest target in this module: within 25 cents. | s1-m02-11 |
| M1 | 25 cents is a quarter of a half step. | s1-m02-11 |
| H9 | Never push or strain to reach one. | s1-m02-11 |
| M1 | Matches 10 random notes inside their comfortable range within 35 cents. | s1-m02-12 |
| M3 | The app picks 1 from your comfortable range. | s1-m03-01 +5 |
| M1 | Where it can measure, the app now compares each step with the reference. | s1-m03-01 |
| H9 | Your comfortable range runs from the lowest to the highest note you can sing easily, softly and without strain. | s1-m03-02 |
| H6 | Stop at the first note that feels tight, scratchy or breathy, or that needs a push. | s1-m03-02 +1 |
| M3 | The app saves only two note names. | s1-m03-02 |
| M3 | The app places the scale inside your comfortable range. | s1-m03-04 +5 |
| T1 | Start each note gently, with no hard click in the throat. | s1-m03-08 |
| T1 | End the sound by stopping the air, not by squeezing the throat. | s1-m03-08 +1 |
| T1 | I started each note without a hard click in my throat. | s1-m03-08 +1 |
| M5 | On screen each note is a short block with a gap after it. | s1-m03-08 +1 |
| H8 | Warm-up routine 2 | s1-m03-09 |
| H8 | Does a three-step warm-up: lip trill, a 1–5 slide and a five-note scale. | s1-m03-09 |
| H8 | This warm-up takes about four minutes. | s1-m03-09 |
| H8 | A warm-up is an easy start, not a workout. | s1-m03-09 |
| H8 | Warm up first with Warm-up routine 2. | s1-m03-10 |
| H8 | Warm up, then after the count-in sing the scale up and down at ♩=70, one note per click. | s1-m03-10 |
| M5 | On the screen its block is twice as long as the block of a quarter note. | s1-m04-01 |
| M5 | Here the screen has five levels, one for each degree from 1 (do) to 5 (sol). | s1-m04-02 |
| M5 | Each coloured block on the screen is one dot of that shape: a higher dot is a higher note. | s1-m04-02 |
| M2 | On the screen, the pitch line should stay flat. | s1-m04-03 |
| T1 | Do not push the sound into one spot, stretch the tongue or push the throat up or down. | s1-m04-03 |
| M3 | The app picks the starting note from your comfortable range. | s1-m04-06 +4 |
| M1 | Every task is moved into your personal key and, where the app can measure, compared in your own octave. | s1-test +3 |
| O1 | Sings do, mi and sol in tune over a tonic drone. | s2-m05-01 |
| O1 | The drone holds do underneath. | s2-m05-01 |
| O1 | Over the drone, sing do-mi-sol four times. | s2-m05-01 |
| O1 | Mi and sol sounded calm over the drone. | s2-m05-01 |
| M3 | The app places the arpeggio inside your comfortable range. | s2-m05-02 +1 |
| M3 | The app keeps all five rounds inside your comfortable range. | s2-m05-03 |
| T1 | No hard push from the throat. | s2-m05-06 |
| M2 | The app places the line inside your comfortable range. | s2-m05-07 |
| H8 | Warm-up routine 3 | s2-m05-09 |
| H8 | Completes the third warm-up routine: lip trill, arpeggio and scale. | s2-m05-09 |
| H8 | This routine adds the arpeggio to your warm-up: trill, arpeggio, then scale. | s2-m05-09 |
| H8 | A warm-up stays easy and quiet. | s2-m05-09 |
| M5 | Some show two degrees on screen, some play two notes. | s2-m06-01 |
| M1 | Sings a major second up and down within 40 cents. | s2-m06-02 |
| M3 | The app picks do from your comfortable range. | s2-m06-02 +11 |
| O1 | Sings a perfect fifth up and down over a drone. | s2-m06-04 |
| O1 | A drone holds do underneath. | s2-m06-04 |
| O1 | When sol is in tune, it blends with the drone and the sound feels calm. | s2-m06-04 |
| O1 | Sol blended with the drone. | s2-m06-04 |
| O1 | While the drone plays, the microphone stays off: listen and compare by ear. | s2-m06-04 |
| O1 | When you sing without the drone, the app checks the notes it can measure. | s2-m06-04 |
| O1 | Sing them over the drone first and compare by ear, then once more without the drone so the app can check the notes it can measure. | s2-m06-04 |
| M3 | The app places the notes inside your comfortable range. | s2-m06-06 +4 |
| M5 | The screen asks for one interval above it: M2, M3, P4 or P5. | s2-m06-08 |
| M5 | Eight tasks: sing the starting note, then the interval shown on screen above it. | s2-m06-08 |
| M1 | Sings ten mixed intervals up and down, at least eight within 40 cents. | s2-m06-13 |
| H8 | Warm up with the anchors before you start: do-re, do-mi, mi-sol, do-fa, do-sol. | s2-m06-13 |
| M8 | You judge your timing by ear; the app does not measure it. | s2-m07-01 +3 |
| M8 | You judge this by ear; the app does not measure it. | s2-m07-10 |
| H3 | Don't shout or whisper to make the contrast. | s2-m08-01 |
| M5 | The app follows only your pitch. | s2-m08-01 |
| M8 | It does not measure loudness, emotion or voice quality; you judge those by ear. | s2-m08-01 |
| M8 | In this course you compare both with your own voice, by ear; the app does not measure loudness. | s2-m08-02 |
| H3 | Your p is soft but still a clear tone, not a whisper. | s2-m08-02 |
| M2 | If the pitch line has gaps, your p is a little too soft. | s2-m08-02 |
| M2 | Hums a four-count swell, growing on 1–2 and fading on 3–4, while the pitch line stays flat. | s2-m08-03 |
| T1 | Louder never means pushing the throat; the top of the swell is your easy f. | s2-m08-03 |
| M2 | The screen shows your pitch, not your loudness: the line should stay flat while you hear the sound rise and fall like a hill. | s2-m08-03 |
| M2 | The pitch line stayed flat while the volume moved. | s2-m08-04 |
| M5 | Before singing, find both breathing windows on the screen. | s2-m08-05 |
| T1 | A long note never means hold your breath. | s2-m08-05 |
| M8 | You judge the stress by ear; the app does not measure loudness. | s2-m08-07 |
| M1 | Sings four notes at p with a clear, non-breathy tone, each within 40 cents. | s2-m08-08 |
| M2 | If the pitch line has gaps, add a little tone, not more air. | s2-m08-08 |
| M1 | The app checks the pitch of the notes it can measure. | s2-m08-08 +1 |
| T1 | My throat stayed relaxed while I sang softly. | s2-m08-08 +1 |
| M3 | The app places the phrase in your comfortable range. | s2-m08-09 |
| M8 | You judge it by ear; the app does not measure it. | s2-m09-01 |
| M5 | Then sing it back on 'la' or in solfège, in time with the line that moves on the screen. | s2-m09-02 |
| M5 | Wait until the motif ends, then sing all four notes on 'la' or in solfège, in time with the line that moves on the screen. | s2-m09-03 |
| M4 | In this lesson the app plays each melody in a key that fits your voice. | s2-m09-06 |
| M1 | Where the app can measure, it compares each note with the melody, in whatever octave you sing it. | s2-m09-06 |
| M5 | Part 1: listen to the full melody and answer 5 map questions on screen. | s2-m09-10 |
| H8 | Your own warm-up and stop signals | s2-m09-11 |
| H8 | Builds a five-minute warm-up order from earlier lessons, runs it once, and names their own stop signals. | s2-m09-11 |
| H8 | A warm-up is an easy start. | s2-m09-11 |
| H8 | Begin gently before the real work and don't strain to make it perfect. | s2-m09-11 |
| H6 | Know your stop signals: pain, burning, hoarseness, a scratchy throat, breathlessness, dizziness or growing effort. | s2-m09-11 |
| H6 | If a warm-up step feels effortful, stop for today; do not go on humming. | s2-m09-11 |
| H8 | Choose your warm-up steps and their order, about five minutes in total. | s2-m09-11 |
| M5 | On the voice screen you sing its last part: 1-2-3-2-1 and 1-3-5-3-1. | s2-m09-11 |
| H8 | My warm-up had a clear order and took about five minutes. | s2-m09-11 |
| H6 | I can name my stop signals: pain, burning, hoarseness, a scratchy throat, breathlessness, dizziness, growing effort. | s2-m09-11 |
| H8 | Plans a short weekly practice cycle with a warm-up, one focus, one run of a melody and a short note, and checks the plan against a checklist. | s2-m09-12 |
| H8 | A session on your own has four parts: your warm-up, one focus from your melody map, one comfortable run of the whole melody, and a short note. | s2-m09-12 |
| H8 | Plan this week: pick three days with at least one rest day between them, and for each one choose your warm-up, one focus, the melody to run and a line for your note. | s2-m09-12 |
| M2 | To memorise, sing each phrase twice with the line on screen, then once without looking. | s2-m09-14 |
| M2 | Learn the study phrase by phrase with the line on screen. | s2-m09-14 |
| M4 | Part 1, echo: the app plays three new two-bar melodies at ♩=70. | s2-m09-15 |
| M2 | Sing it from memory if you can; the line on screen is allowed. | s2-m09-15 |
| M1 | Sings the five vowels 'ah', 'eh', 'ee', 'oh', 'oo' on one note, each one within 35 cents. | s3-m10-01 |
| M3 | The app picks one comfortable note in your range. | s3-m10-01 |
| M2 | Moves through 'ah-eh-ee-oh-oo' on one held note, on do, mi and sol, with a flat pitch line. | s3-m10-02 |
| M2 | Watch the pitch line while you hold the note. | s3-m10-02 |
| T1 | Don't hold your breath to make it last. | s3-m10-02 |
| M1 | Sings 1-2-3-2-1 on a light "ng" and keeps every note within 35 cents. | s3-m10-03 |
| M1 | Glide gently from note to note but arrive on each one; the app checks the pitch of the notes it can measure. | s3-m10-03 |
| M1 | Opens from 'mm' to 'ah' on each note of 5-4-3-2-1 without the pitch moving, every note within 35 cents. | s3-m10-04 |
| M1 | Sings 1-3-5-3-1 in the comfortable range on 'ee', 'ah' and 'oo', easing the vowel on sol, every note within 35 cents. | s3-m10-05 |
| M1 | Sings a four-bar original line with words in a language they speak, keeping that language's vowels clear and every note within 35 cents. | s3-m10-06 |
| M1 | The app checks the notes it can measure. | s3-m10-06 |
| M1 | Sings 1-2-3-2-1 once with a bright colour and once with a dark colour, compares the two by ear, and keeps every note within 35 cents. | s3-m10-08 |
| M8 | The app does not measure colour. | s3-m10-08 |
| M1 | It checks the pitch of the notes it can measure; you judge the colour by ear. | s3-m10-08 |
| M1 | Sings 1-2-3-2-1 softly (p), then moderately strong (mf), clearly louder, with every note within 35 cents. | s3-m10-09 |
| T1 | Keep the throat and neck as loose as in the soft round. | s3-m10-09 |
| M8 | The app checks the pitch of the notes it can measure; it does not measure loudness. | s3-m10-09 |
| T1 | My throat and neck stayed as loose as in the soft round. | s3-m10-09 |
| M1 | Sings an original eight-bar song at ♩=70 so that the words are clear, on time and within 35 cents. | s3-m10-11 |
| M5 | The singing screen shows only the notes, so learn the words by heart before you start. | s3-m10-11 |
| M1 | Sings an original eight-bar vocalise at ♩=60, changing vowels on held notes while every note stays within 35 cents. | s3-m10-12 |
| M5 | Learn the vowel plan above by heart; the singing screen shows only the notes. | s3-m10-12 |
| M2 | The screen draws your pitch as a curve; a sudden large step shows as a jump. | s3-m11-02 |
| M3 | The app places the pattern inside your comfortable range; your break may lie near sol or not. | s3-m11-05 |
| M1 | Sings the leap 1-5-1 four times as one connected line, even when sol lies in another register, with notes within 35 cents. | s3-m11-07 |
| M1 | Sings three climbing notes softly, each clearly softer than a medium do and within 35 cents. | s3-m11-08 |
| H3 | Soft still means a clear, steady tone, not a whisper. | s3-m11-08 +1 |
| M8 | Compare your soft notes with your medium do by ear; the app checks the pitch of the notes it can measure, not the loudness. | s3-m11-08 |
| M2 | The screen draws your pitch. | s3-m11-09 |
| M8 | The app does not save this note. | s3-m11-09 |
| H8 | Register warm-up | s3-m11-10 |
| H8 | Completes a register warm-up: lip-trill sirens, octave slides on “oo” and five-note scales. | s3-m11-10 |
| M5 | Do steps 1 and 2 on your own; the screen gives only the scale of step 3. | s3-m11-10 |
| H4 | Sing in blocks of at most 10 minutes, with at least 15 quiet minutes in between. | s3-m11-11 |
| H7 | Each shows a practice-day situation; choose what to do: sip water and go on, take a quiet break, plan a shorter, lighter session, or end for today. | s3-m11-11 |
| M3 | The app places it inside your comfortable range. | s3-m11-12 |
| O1 | Sings the minor arpeggio 1-♭3-5-♭3-1 four times over a drone, in tune. | s3-m12-02 |
| O1 | A drone holds 1 underneath. | s3-m12-02 |
| O1 | When 5 is in tune it blends with the drone; ♭3 sounds soft and shaded above it. | s3-m12-02 |
| O1 | Over the drone, sing 1-♭3-5-♭3-1 on “la” four times and hold the last 1. | s3-m12-02 |
| O1 | 5 blended with the drone. | s3-m12-02 |
| O1 | The microphone stays off while the drone plays: listen and compare by ear. | s3-m12-02 |
| O1 | When you sing the pattern alone, without the drone, the app checks the pitch of the notes it can measure. | s3-m12-02 |
| M3 | The app places it in your comfortable range. | s3-m12-09 +3 |
| M5 | The app shows the melody in degrees: a pickup and 19 bars. | s3-m12-10 |
| M1 | The source is in cut time (two half-note beats per bar); the app counts quarters. | s3-m12-10 |
| M3 | The app gives you do in your own comfortable range. | s3-m13-01 |
| M1 | The app checks only the pitch here, and only of the notes it can measure. | s3-m13-02 +5 |
| M3 | The app still gives you do in your own range. | s3-m13-04 +1 |
| M2 | The app places the line in your comfortable range. | s3-m13-11 |
| M2 | Watch the pitch line: it should run on from note to note without a gap. | s3-m14-01 |
| T1 | The throat stays open and easy. | s3-m14-02 |
| T1 | Make the accent with a little more air, not with a tighter throat or a hard click at the start. | s3-m14-04 |
| M8 | The app does not measure loudness. | s3-m14-04 |
| T1 | My throat stayed easy on the accents. | s3-m14-04 |
| H6 | If the throat tightens or you get tired, end the lesson for today. | s3-m14-06 +8 |
| T1 | The tongue makes the start, not the throat. | s3-m14-07 |
| M3 | The app moves the passage into your personal key. | s3-m14-08 +1 |
| M3 | The app moves the lesson into your personal key. | s3-m14-09 +4 |
| M5 | The screen shows the words under the notes with the breath marks. | s3-m14-09 +1 |
| M5 | The small commas on the screen show places to breathe. | s3-m14-08 |
| M5 | The screen does not draw the slurs, so join all the notes from one breath mark to the next. | s3-m14-08 |
| M5 | The screen shows the beginning; the rest appears as you sing. | s3-m14-08 +8 |
| M1 | Sings four short original phrases and ends each one gently, with the last note within 35 cents. | s3-m14-10 |
| H9 | A note that needs a push, a lifted chin or a tight throat is outside your range today. | s4-m15-01 |
| M8 | The app never scores how high or how low you go, and it does not sort voices into types. | s4-m15-01 |
| H8 | Warm up first. | s4-m15-01 +2 |
| H6 | Stop for today if you pushed, if your throat feels tight or scratchy, or for pain or effort that keeps growing. | s4-m15-01 |
| H9 | If your throat feels tight, stop singing for today. | s4-m15-02 +15 |
| M5 | The screen does not mark them here, so turn back while the sound is still easy. | s4-m15-02 |
| M3 | The app places as many rounds as it can inside your comfortable range. | s4-m15-03 +1 |
| H6 | Stop at the first round where sol feels tight, scratchy or pushed. | s4-m15-03 |
| M1 | Sings 1-3-1 in the comfortable range four times with a clear, ringing tone, keeping the notes within 35 cents. | s4-m15-08 |
| M3 | Re-measure your comfortable range | s4-m15-09 |
| M3 | Then the screen shows today's new limit as a note name. | s4-m15-09 |
| M3 | The app saves the new notes, and later lessons place exercises inside them. | s4-m15-09 |
| M3 | Then look at today's new limit on screen. | s4-m15-09 |
| H3 | My soft notes were clear, not whispered. | s4-m15-11 |
| M2 | Holds four notes in the comfortable range for 4 to 6 seconds each, with a flat pitch line. | s4-m15-12 |
| M3 | The app picks four notes in your saved range and keeps away from its edges. | s4-m15-12 |
| H6 | Fatigue signs and cool-down | s4-m15-13 |
| H6 | Recognises signs of vocal fatigue and ends a session with a soft humming cool-down. | s4-m15-13 |
| H6 | Signs of fatigue: a voice that feels heavy, a scratchy throat, notes that need more effort than at the start, or a top note that keeps getting lower. | s4-m15-13 |
| H6 | Stop at once, and for today, for pain, burning, dizziness, breathlessness, a scratchy throat or effort that keeps growing. | s4-m15-13 |
| M1 | The app shows your pitch line and, where it can measure, checks only that the notes are in order and each within 30 cents; don't strain to make them perfect. | s4-m15-13 |
| H6 | I checked my voice for fatigue signs before the cool-down. | s4-m15-13 |
| H6 | I stopped singing for the day if I noticed a fatigue sign. | s4-m15-13 |
| H6 | First check your voice for fatigue signs. | s4-m15-13 |
| H9 | If I hummed, I did it without straining. | s4-m15-13 |
| H8 | Warm up first with the full-range sirens, and keep the top light. | s4-m15-14 |
| H8 | Warm up, then after the count-in sing 1-3-5-8-9-8-5-3-1 at ♩=76, one note per click, and hold the last 1 for two clicks. | s4-m15-14 |
| M5 | The screen draws the shape of each slide; you check it yourself. | s4-m16-06 |
| T1 | My throat stayed loose during the slides. | s4-m16-06 |
| M8 | Time is free here; the app shows your pitch line and judges nothing. | s4-m16-08 |
| M8 | The app checks the notes it can measure here, not how much you swing; you judge the swing by ear. | s4-m16-09 |
| M4 | The sample and the screen give even eighths; you make them long-short. | s4-m16-09 |
| M5 | First answer 3 on-screen questions about the form: put its three lines in order, then name the chord in two given bars. | s4-m16-10 |
| M1 | When the app checks your singing, it checks the main notes it can measure, not these ornaments. | s4-m17-01 |
| M8 | The pitch line shows where you land; nothing is scored here. | s4-m17-09 |
| T1 | The movement is in the pitch, not in the jaw or the throat. | s4-m17-10 |
| M5 | The screen marks each one. | s4-m17-11 |
| M8 | The app measures only main notes, and not all of them. | s4-m17-11 |
| H6 | Start light; if the throat tightens or you get tired, end the lesson for today. | s4-m17-11 |
| O1 | Singing against a drone | s4-m18-01 |
| O1 | Sings do, mi and sol, each within 30 cents, and then the same notes over a drone on do, by ear. | s4-m18-01 |
| M1 | When you sing your part alone, the app checks the notes it can measure, with the phone's own microphone. | s4-m18-01 +15 |
| O1 | While a drone or another voice plays, the microphone stays off: listen and compare by ear. | s4-m18-01 +15 |
| M7 | Headphones are fine then, at a low volume. | s4-m18-01 +15 |
| O1 | A drone is one note that keeps sounding. | s4-m18-01 |
| O1 | When your note is in tune with the drone, the two sounds blend and feel calm. | s4-m18-01 |
| O1 | Do melts into the drone. | s4-m18-01 |
| O1 | Hear the drone, then aim for your own note. | s4-m18-01 |
| O1 | Do blended into one sound with the drone. | s4-m18-01 |
| M1 | Do this 4 times; the app checks the notes it can measure. | s4-m18-01 |
| O1 | Then start the drone, listen for a few seconds, and sing the same notes over it 4 times, comparing by ear. | s4-m18-01 |
| M1 | Sing these 4 holds alone on 'oo', about 4 seconds each, with a rest after each; the app checks the notes it can measure. | s4-m18-02 |
| M1 | When you sing the notes alone, the app accepts them in any octave. | s4-m18-03 |
| M1 | Then sing the 6 notes alone, do, mi, sol, fa, re, do, with a rest after each; the app checks the notes it can measure. | s4-m18-03 |
| O1 | Then listen to one bar of the accompaniment and sing your four bars on 'la' under the melody at ♩=70. | s4-m18-04 +2 |
| O1 | Then listen to one bar of the accompaniment and sing your four bars on 'la' over the melody at ♩=70. | s4-m18-05 |
| O1 | Then listen to one bar of the accompaniment and sing your four bars on 'la' above the other voice at ♩=70. | s4-m18-08 |
| O1 | Then listen to one bar of the accompaniment and sing your eight bars on 'la' under the melody at ♩=70. | s4-m18-09 |
| M1 | Listen to the count-in, wait two bars, then sing the melody alone on 'la'; the app checks the notes it can measure. | s4-m18-10 +1 |
| M2 | Holds the eight long notes of an original backing part on 'oo', each with a flat pitch line, then under a melody by ear. | s4-m18-12 |
| M1 | First sing the eight long notes alone on 'oo', one per bar; the app checks the notes it can measure. | s4-m18-12 |
| O1 | Then listen to one bar of the accompaniment, sing them again while the melody plays and compare by ear. | s4-m18-12 |
| M5 | The screen shows both parts; yours is the lower one, in filled blocks. | s4-m18-13 |
| M1 | Read your part in the explanation, then sing your eight bars alone on 'la' at ♩=70; the app checks the notes it can measure. | s4-m18-13 |
| O1 | Then listen to one bar of the accompaniment, sing them again under the upper part and compare by ear. | s4-m18-13 |
| O1 | The accompaniment plays each chord and holds it. | s4-m18-14 |
| M1 | First sing the root, third and fifth of all 8 chords alone on 'la', about two seconds each, with a rest after each chord; the app checks the notes it can measure. | s4-m18-14 |
| O1 | Then sing them while the app plays the chords: when a chord starts, sing its three notes, then rest until the next chord starts. | s4-m18-14 |
| M5 | The app accepts both. | s4-m18-15 |
| M1 | First sing the four thirds alone on 'oo', about 4 seconds each, with a rest between them: mi, la, ti, mi; the app checks the notes it can measure. | s4-m18-15 |
| M1 | Listen to your part, then sing the sixteen bars alone on 'la' at ♩=76; the app checks the notes it can measure. | s4-m18-16 |
| M5 | The app shows the whole melody in degrees: a pickup and 10 bars. | s4-m19-02 |
| M5 | The app shows the 16-bar melody in degrees. | s4-m19-04 +2 |
| M5 | The app shows the melody in degrees: a pickup of three eighths and 16 bars. | s4-m19-03 |
| M3 | The app moves the song into your personal key; the screen shows the words under the notes. | s4-m19-06 |
| M1 | The printed song has a few small grace notes near the end; the app leaves them out, so sing only the main notes. | s4-m19-06 |
| M5 | The app shows the first verse in degrees: a pickup of two eighths on beat 3, then 16 bars in 3/4, counted in quarter notes. | s4-m19-06 |
| M5 | The screen shows the words under the notes. | s4-m19-07 +1 |
| M5 | The app shows the first verse in degrees: 14 bars in 2/4, from the voice entry to the end of the verse. | s4-m19-07 |
| M1 | The tempo counts the big beats, ♩.=56; the app's click counts quarter notes, so the same speed shows as ♩=84. | s4-m19-08 |
| M5 | The app shows the first verse in degrees. | s4-m19-08 |
| M5 | The screen shows them under the notes with the breath marks. | s4-m19-09 |
| M5 | The app shows the first section in degrees: 9 bars in 4/4, from the voice entry to the end of the first section. | s4-m19-09 |
| M1 | The app leaves them out; sing only the main note. | s4-m19-09 |
| M5 | The screen shows soft and strong marks from the Ostinato edition. | s4-m19-11 |
| M1 | The app counts 6/8 in three beats per bar, one beat for every two eighth notes, at ♩=66. | s4-m19-13 |
| M3 | The app moves the vocalise into your personal key. | s4-m19-14 |
| M5 | The app shows the eight bars in degrees. | s4-m19-15 |
| M5 | In movable do, its notes are la, ti, do, mi and fa; the app writes them as degrees 1, 2, b3, 5 and b6, with la as 1. | s4-m19-17 |
| M5 | The app shows the 14-bar melody in degrees. | s4-m19-17 |
| M5 | Then sing one phrase at a time without looking at the screen. | s4-m19-19 |
| M5 | Look away from the screen while you sing. | s4-m19-19 |
| M5 | Practise it from memory phrase by phrase, without looking at the screen. | s4-m19-19 |
| M2 | Sing from memory if you can; the line on screen is allowed. | s4-m19-21 |
| T1 | Start light and keep your throat loose. | s4-test |
| O1 | The app plays the upper part and you sing the lower part. | s4-test |
| H8 | Warm up first, then complete five parts. | s4-test |

## Sources

- [S1] National Institute on Deafness and Other Communication Disorders (NIH), "Taking Care of Your Voice", updated March 2021. https://www.nidcd.nih.gov/health/taking-care-your-voice
- [S2] Stachler and others, "Clinical Practice Guideline: Hoarseness (Dysphonia) (Update)", American Academy of Otolaryngology–Head and Neck Surgery Foundation, 2018. Abstract only. https://pubmed.ncbi.nlm.nih.gov/29494321/
- [S3] British Voice Association, "Lift your voice without hurting it", 2022. https://britishvoiceassociation.org.uk/wp-content/uploads/free-voice-care-literature/Lift%20your%20voice%20without%20hurting%20it.pdf
- [S4] American Speech-Language-Hearing Association, "Losing Your Voice? Millions Experience Persistent Problems Each Year", 10 April 2026. https://www.asha.org/news/2026/losing-your-voice-millions-experience-persistent-problems-each-year
- [S5] NHS, "Laryngitis", reviewed 17 January 2024. https://www.nhs.uk/conditions/laryngitis/
- [S6] British Voice Association, World Voice Day pictures, no year shown. "Rest your voice" https://britishvoiceassociation.org.uk/resource/rest-your-voice/ https://britishvoiceassociation.org.uk/resource/dont-whisper/ https://britishvoiceassociation.org.uk/resource/listen-to-your-voice/ https://britishvoiceassociation.org.uk/resource/warm-up-your-voice/
- [S7] NHS Fife, voice care information leaflet, no year noted. https://www.nhsfife.org/media/35663/voice-care-information-written.pdf
- [S8] Alfred Music, "Choral Warm-Ups That Actually Work" (title shortened), 12 August 2026. https://www.alfred.com/blogs/alfred-music-blog/choral-warm-ups-that-actually-work-a-directors-guide-to-the-first-ten-minutes-of-rehearsal
- [S9] Trinity College London, singing warm-ups, words of the teacher Elaine Tudor-Williams, no year noted. https://resources.trinitycollege.com/sing/warm-ups
- [S10] Jenevora Williams, "Boiling frogs and tipping points", Association of British Choral Directors, May 2020. Abstract only. https://abcd.org.uk/our-journal/published-articles/boiling-frogs-and-tipping-points/
- [S11] American Academy of Teachers of Singing, "Teaching Children to Sing", 2003. https://www.americanacademyofteachersofsinging.org/?p=2677
- [S12] Skelton, "The Child's Voice" (title shortened), Journal of Singing 63(5), 2007, pages 537–544. https://www.nats.org/_Library/Kennedy_JOS_Files_2013/JOS-063-5-2007-537.pdf
- [S13] Duke Health, "Vocal pacing", updated 28 November 2022. https://www.dukehealth.org/blog/vocal-pacing
- [S14] Mount Sinai, Grabscheid Voice and Swallowing Center, "Tips", no year noted. https://www.mountsinai.org/locations/grabscheid-voice-swallowing-center/our-services/professional-performance-voice-care/tips
- [S15] Hunter and Titze, "Quantifying vocal fatigue recovery", Annals of Otology, Rhinology & Laryngology 118(6), 2009, pages 449–460. https://pmc.ncbi.nlm.nih.gov/articles/PMC3311979
- [S16] Oxford University Hospitals NHS, "Ten ways to keep your voice sounding great", October 2025. https://www.ouh.nhs.uk/media/soqnqnzq/111565voice.pdf
- [S17] Rubin and others, "Laryngeal hyperfunction during whispering", Journal of Voice 20(1), 2006, pages 121–127. Abstract only. https://pubmed.ncbi.nlm.nih.gov/16503476/
- [S18] Pamelia S. Phillips, "Practicing Your Singing: Getting Started", Dummies.com, 2016. https://www.dummies.com/article/practicing-your-singing-getting-started-199684
- [S19] Stony Brook Medicine, singing voice advice (Dr. Mortensen), 16 April 2019. https://renaissance.stonybrookmedicine.edu/node/15129
- [S20] National Association of Schools of Music and Performing Arts Medicine Association, "Protecting Your Vocal Health", student sheet, copy of June 2014 at Liberty University. https://www.liberty.edu/music/wp-content/uploads/sites/26/2019/05/Vocal_Health_June_2014.pdf
- [S21] Cambridge University Hospitals NHS, "Lip trills exercises", approved 29 October 2026. https://www.cuh.nhs.uk/patient-information/lip-trills-exercises/
- [S22] Sandra Rojas, "5 tips to take the best care of your voice …" (title shortened), The Conversation, 4 January 2023. https://theconversation.com/5-tips-to-take-the-best-care-of-your-voice-for-everyone-who-sings-from-a-speech-pathologist-193222
- [S23] Titze, "Quantifying Tessitura in a Song", Journal of Singing 65(1), 2008, pages 59–61. https://www.vocology.utah.edu/_resources/documents/quantifying_tessitura_titze.pdf
- [S24] Barbershop Harmony Society, "Intro to Healthy Singing", 12 January 2018. https://barbershop.org/healthy-singing
- [S25] Sydney Voice Lab, "Acoustic Analysis Normative Data Reference Sheet", April 2025. https://www.sydney.edu.au/content/dam/corporate/documents/faculty-of-medicine-and-health/research/research-centres/sydney-voice-lab/acoustic-analysis-normative-data-reference-sheet-20250416_v4.0-sydney-voice-lab.pdf.coredownload.pdf
- [S26] Chorus America, "How do I control my voice break?", 17 February 2011. https://chorusamerica.org/singers/how-do-i-control-my-voice-break
- [S27] Cambridge University Hospitals NHS, "Breathing exercises", approved 11 November 2026. https://www.cuh.nhs.uk/patient-information/breathing-exercises/
- [S28] Unity Health Toronto, "Breathing and relaxation for voice", June 2023 in the address. https://unityhealth.to/wp-content/uploads/2023/06/breathing-and-relaxation-for-voice.pdf
- [S29] NHS, "Dizziness", reviewed 21 April 2023. https://www.nhs.uk/symptoms/dizziness/
- [S30] Pamelia S. Phillips, "Taking Your Singing Agility to New Levels", Dummies.com, no year noted. https://www.dummies.com/article/taking-your-singing-agility-to-new-levels-178489
