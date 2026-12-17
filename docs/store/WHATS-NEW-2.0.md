# What's new in 2.0: store text draft (OST-081)

**Draft.** Written 2026-12-17 against `main` at `f7090fbe` (app `2.0.0+13`). Nothing was entered in any store panel. The final lesson count belongs to the release candidate: the numbers in the two descriptions are measured by `tool/count_lessons.py` and kept in step by `python3 tool/lesson_tool.py sync`; the what's-new text below carries no lesson number on purpose. Only features that are open on this main with every closed flag closed are claimed (`docs/release/FEATURE-INVENTORY-2.0.md`). The live stores carry 1.0.2; "new for a 1.x user" is judged against the 1.0.2 store text (`git show origin/release/1.0.2:docs/store/listing.json`, 60 guitar lessons, no per-note marking claim). Slice 2 (the other 12 languages) is not part of this file.

## English (what's new)

```
Ostinato 2.0 is a bigger, more hands-on release.

• Play along with a click and a scrolling tab: the app listens and marks every note as correct, different note or couldn't hear.
• A much larger guitar course, with level tests that go part by part.
• New ear training course: on-screen drills, clapping lessons, and a list of the drills you found tricky.
• A free tuner with alternate tunings, and a setup wizard for phone placement, room noise and latency.
• A streak and a weekly goal for measured practice.
• Left-handed view and colour-blind-friendly colours.
• The app and its course text in 14 languages.

Level 1 of each course is free.
```

## Türkçe (yenilikler)

```
Ostinato 2.0 daha geniş ve daha uygulamalı bir sürüm.

• Klik ve akan tabla birlikte çal: uygulama dinler ve her notayı işaretler: doğru, farklı nota ya da duyamadım.
• Çok daha geniş bir gitar kursu; seviye testleri bölüm bölüm ilerler.
• Yeni kulak eğitimi kursu: ekran alıştırmaları, alkış dersleri ve zorlandığın alıştırmaların listesi.
• Alternatif akortlu ücretsiz akort aleti; telefonun yeri, oda sesi ve gecikme için kurulum sihirbazı.
• Ölçülü pratik için seri ve haftalık hedef.
• Solak görünümü ve renk körlüğüne uygun renkler.
• Uygulama ve ders metinleri 14 dilde.

Her kursun 1. seviyesi ücretsiz.
```

Length: English about 640 characters, Turkish about 650 (limit 4000 each for App Store and Play).

## Claim to evidence

Inventory rows are the rows of Table B in `docs/release/FEATURE-INVENTORY-2.0.md`; "Table A" is its flag table. Nothing here was run on a device: every row is read from the code and tests named.

| # | Claim (where it appears) | Evidence that it is open on main |
|---|---|---|
| 1 | The app listens while you play with a click and a scrolling tab and marks each note correct, different note or couldn't hear (what's new; descriptions "HOW PRACTICE WORKS"; subtitle; promotional text; short description) | Inventory row "Measured practice loop" (open): `lib/app/practice/loop/`, `lib/app/audio/`. Words: `assets/l10n/en.json` entries "Different note", "Couldn't hear" and "Play with a click and a scrolling tab; every note is marked correct, different note or couldn't hear". Not verified on a device. |
| 2 | "Couldn't hear" is its own result, never counted as a different note (descriptions) | `assets/l10n/en.json`: "Accuracy counts only the notes I could decide; \"couldn't hear\" is reported apart." Carried over from the 1.0.3 text. |
| 3 | Each module ends with a checkpoint that opens the next; unmeasurable lessons (chords) are finished by a self-check labelled self-reported (descriptions) | `assets/l10n/en.json`: "This checkpoint opens the next module.", "Progress is marked as self-reported." Row "Level tests (part by part)" (open). |
| 4 | Tempo ladder and "Wait for me" (descriptions) | `assets/l10n/en.json`: "The tempo ladder", "Wait for me: On". |
| 5 | Streak and weekly goal count measured practice; results stay on this phone (descriptions; what's new) | Row "Weekly goal and weekly streak (local)" (open): `lib/app/retention/`; row "Practice records and history on device" (open); `docs/store/PRIVACY-DECLARATIONS-2.0.md` table 1 rows 9 and 10 (device files, no sync) and flag `ostinatoProgressSyncAvailable` false (Table A). |
| 6 | Guitar course with level tests, much larger than in 1.x (what's new; descriptions give the totals) | Row "Guitar course ... + 5 level tests" (open): `content/v1/gtr/`; totals from `python3 tool/count_lessons.py` (guitar 268 + 5, ear 69 + 2, total 337 + 7 at this main). 1.0.2 text said 60 guitar lessons. |
| 7 | Level tests go part by part, repeat only the part not passed (what's new; descriptions) | Row "Level tests (part by part)" (open): `lib/app/test_flow/`; `assets/l10n/en.json`: "For a part that did not pass, redo its module checkpoint, then retake only that part." |
| 8 | Ear training: on-screen drills on intervals, chords, scales, rhythm, melody; answers checked on screen (what's new; descriptions) | Row "Ear course ..." (open): `content/v1/ear/`, `lib/app/drill/`; flag `ostinatoEarTrainingOpen` true (Table A). |
| 9 | Clapping lessons listen to your claps with the click (what's new; descriptions) | Same row: "clapping lessons"; `test/ear_clap_practice_test.dart`. Clapping measurement on a phone is listed under "device" in the inventory: not verified on a device. |
| 10 | Drills you found tricky are listed and can be practised again (what's new; descriptions) | Row "Ear weak points and review due" (open): `lib/app/course/ear_weak_points*.dart`; card text "Exercises you found tricky" and action "Practise again" in `lib/app/course/ear_weak_points_copy.dart:14,25`. |
| 11 | Singing is not measured, checked by yourself, labelled self-reported (descriptions) | `assets/l10n/en.json`: "SELF-REPORTED"; row "Ear course" (clapping and on-screen drills only; no singing measurement listed). Carried over from the 1.0.3 text. |
| 12 | Free tuner with auto, manual, chromatic modes and alternate tunings such as Drop D and DADGAD (what's new; descriptions) | Row "Tuner" (open): `lib/app/tuner/`; `assets/l10n/en.json`: "Drop D", "DADGAD"; free: `lib/app/screens/library_screen.dart:219` ("a free tool"); FAQ answer 4. Mode names carried over from the 1.0.3 text; not re-read in code here. |
| 13 | Setup wizard: phone placement, room noise, latency check, tuning (what's new; descriptions) | Row "Setup wizard and room calibration" (open): `lib/app/practice/setup/`. |
| 14 | Left-handed view and colour-blind-friendly colours; results also use shapes and symbols (what's new; descriptions) | Row "Settings: ... left-handed and colour-blind display" (open); `test/practice_display_test.dart`. Shapes and symbols: carried over from the 1.0.3 text, not re-read here. |
| 15 | App and course text in 14 languages (what's new; descriptions) | Row "14 languages" (open): `assets/l10n/`, counted from the `pubspec.yaml` asset list in the inventory. |
| 16 | Level 1 of each course is free; guitar level 1 48 lessons plus a test, ear level 1 33 lessons plus a test; no account needed for free lessons (what's new; promotional text; descriptions) | `lib/app/course_access.dart:15-18`; FAQ answer 4 (free lessons without an account); the level-1 numbers are measured by `tools/validate_store_listing_counts.py` from the `*-s1-*` files. |
| 17 | Later levels need a membership with a monthly and a yearly plan; prices shown in store and app before buying (descriptions) | Row "One subscription, monthly and yearly" (open); `ostinatoPaidFeaturesAvailable` true (Table A). No price, currency or trial length is written in either text. |
| 18 | Sound is analysed on the device, no recordings leave the phone, "Listen to my own recording" off by default and deleted on the next run or on leaving the lesson (descriptions) | Row "Recording of own playing" (open as a setting); `PRIVACY-DECLARATIONS-2.0.md` table 1 rows 13 and 14. Row 13 states its own limits (no device capture, native code not covered by the test): the wording is carried over unchanged from the 1.0.3 text; not verified beyond that table. |
| 19 | Payment and renewal paragraph, terms and privacy links (descriptions) | Row "One subscription ..." (terms and privacy links open); paragraph unchanged from the 1.0.3 text; the Play variant is kept in `$descriptionPlayPaymentParagraph`. |

## Left out on purpose (closed by flag or partly, per the inventory)

Camera lessons and live camera practice, posture checks, stage home, first-three-minutes flow, ghost screen, listen-try-fix-repeat, voice and piano courses, progress sync across devices, crash reporting, parental consent. None is mentioned and nothing says "coming soon". The teacher or expert word is not used (the OST-017 test forbids it in the listing files).
