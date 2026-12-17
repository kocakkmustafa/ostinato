# What's new in 2.0: store text draft (OST-081)

**Draft.** Written 2026-12-17 against `main` at `f7090fbe` (app `2.0.0+13`). Nothing was entered in any store panel. The final lesson count belongs to the release candidate: the numbers in the two descriptions are measured by `tool/count_lessons.py` and kept in step by `python3 tool/lesson_tool.py sync`; the what's-new text carries no lesson number on purpose. Only features that are open on this main with every closed flag closed are claimed (`docs/release/FEATURE-INVENTORY-2.0.md`).

**Base for "new".** A line is "new" only if it is absent from what a 1.x user already has: the shipped 1.0.2 tree (`origin/release/1.0.2`; the `docs/store/listing.json` on that branch is an old draft and is not used) and the live App Store 1.0.2 text read on 2026-12-03 (`scratch/2026-12-01-ostinato-orchestration/asc-1.0.2-canli-metin-2026-12-03.json`). The live text already says: 240 guitar and 50 ear training lessons, play along with a click and a scrolling tab with every note marked, ear drills, clapping lessons, level tests part by part, tuner with alternate tunings, setup wizard, streak and weekly goal, left-handed and colour-blind display. None of those is news. What could not be proven absent in 1.0.2 is left out (see the end). Slice 2 (the other 12 languages) is not part of this file.

## English (what's new)

```
Ostinato 2.0 adds more to practise and a few things to make practice easier.

• More lessons in both the guitar course and the ear training course.
• More free lessons: level 1 of each course is longer.
• Ear training now lists the drills you found tricky, with a "Practise again" button.
• Settings has a new "Help and feedback" row that opens the support page.
```

## Türkçe (yenilikler)

```
Ostinato 2.0 pratik yapacağın daha fazla ders ve işini kolaylaştıran birkaç yenilik getiriyor.

• Gitar kursunda da kulak eğitimi kursunda da daha fazla ders var.
• Daha fazla ücretsiz ders: her kursun 1. seviyesi daha uzun.
• Kulak eğitimi artık zorlandığın alıştırmaları "Yeniden çalış" düğmesiyle listeliyor.
• Ayarlar'da yeni bir "Yardım ve geri bildirim" satırı destek sayfasını açıyor.
```

Each text is about 350 characters (limit 4000).

## What's-new claim to evidence (1.0.2 column and main column)

Counts below are file counts under `content/v1/<course>/`, test files (`*-test.json`, `*-test-a.json`, `*-test-b.json`, the pattern of `tool/count_lessons.py`) removed, taken with `git ls-tree -r --name-only <ref> -- content/v1/<course>` on each tree. Nothing was run on a device.

| Claim | 1.0.2 (shipped; how absence was shown) | main (open) |
|---|---|---|
| More guitar lessons | `origin/release/1.0.2`: 240 files, 5 are tests, so 235 lessons; the live text says 240 (it counts tests too) | 273 files, 5 tests, 268 lessons (`python3 tool/count_lessons.py`): 33 more lessons. Row "Guitar course" (open) |
| More ear training lessons | `origin/release/1.0.2`: 50 files, 2 tests, 48 lessons; the live text says 50 | 71 files, 2 tests, 69 lessons: 21 more lessons. Row "Ear course" (open) |
| Level 1 of each course is longer (so more is free) | Level 1 = `<course>-s1-*` lesson files: guitar 39, ear 24 (`git ls-tree` on the 1.0.2 tree); live text says 40 and 25 lessons | guitar 48, ear 33 (measured by `tools/validate_store_listing_counts.py`, which the description numbers follow); free scope `lib/app/course_access.dart:15-18` |
| Ear training lists drills you found tricky, with "Practise again" | `git grep -i "found tricky" origin/release/1.0.2 -- lib assets/l10n` finds nothing; `ear_weak_points*` is not in the 1.0.2 `lib` | `lib/app/course/ear_weak_points_copy.dart:14,25`; card shown by `lib/app/practice/loop/v1_practice_list_screen.dart:519`; inventory row "Ear weak points and review due" (open) |
| Settings "Help and feedback" row opens the support page | `git grep -i "help and feedback" origin/release/1.0.2 -- lib assets/l10n/en.json` finds nothing; no `settings_help_row.dart` | `lib/app/screens/settings_help_row.dart:88`, placed in Settings at `lib/app/screens/settings_screen.dart:142`; string in `assets/l10n/en.json` |

## Left out of the what's-new text (not provable as new)

- Lesson text in 14 languages: 1.0.2 already ships all 14 `assets/l10n/<lang>.json` files with lesson text (checked: `ja.json` at 1.0.2 holds Japanese lesson sentences).
- Large-text layout, keyboard navigation, reduce-motion, contrast work: the inventory lists accessibility as covered by widget tests only, and absence in 1.0.2 was not proven.
- Clearer error and account messages: no single string pair was proven absent in 1.0.2.
- Per-note marking, ear drills, clapping, level tests, tuner, setup wizard, streak and weekly goal, left-handed and colour-blind display: already in the live 1.0.2 text.
- Everything closed by a flag (camera, stage home, first three minutes, ghost screen, listen-try-fix-repeat, voice and piano, sync, crash reporting, parental consent). No "coming soon".

## Claims in the two descriptions: evidence on main

These are the descriptions' claims, not news. Rows are those of Table B in `docs/release/FEATURE-INVENTORY-2.0.md`. Most sentences are carried over from the 1.0.3 package text and match the live 1.0.2 text.

| # | Claim | Evidence that it is open on main |
|---|---|---|
| 1 | The app listens while you play with a click and scrolling tab and marks each note correct, different note or couldn't hear (subtitle, promotional text, short description, description) | Row "Measured practice loop" (open): `lib/app/practice/loop/`, `lib/app/audio/`; `assets/l10n/en.json` "Different note", "Couldn't hear". Not verified on a device. |
| 2 | "Couldn't hear" is its own result | `assets/l10n/en.json`: "Accuracy counts only the notes I could decide; \"couldn't hear\" is reported apart." |
| 3 | Checkpoint per module; unmeasurable lessons end in a self-check labelled self-reported | `assets/l10n/en.json`: "This checkpoint opens the next module.", "Progress is marked as self-reported." |
| 4 | Tempo ladder and "Wait for me" | `assets/l10n/en.json`: "The tempo ladder", "Wait for me: On" |
| 5 | Streak and weekly goal count measured practice; results are saved on this phone and not synced between devices | Row "Weekly goal and weekly streak (local)" (open); `PRIVACY-DECLARATIONS-2.0.md` table 1 rows 9 and 10; flag `ostinatoProgressSyncAvailable` false. The declarations do not verify OS backup, so the text does not say results never leave the phone. |
| 6 | Totals and per-course lesson and test counts | `python3 tool/count_lessons.py` (guitar 268 + 5, ear 69 + 2, total 337 + 7 at this main); gate `tools/validate_store_listing_counts.py` |
| 7 | Level tests go part by part | Row "Level tests (part by part)" (open); `assets/l10n/en.json` "retake only that part" |
| 8 | Ear drills on intervals, chords, scales, rhythm, melody; clapping lessons | Row "Ear course" (open); `ostinatoEarTrainingOpen` true; clapping measurement on a phone is "device" in the inventory: not verified on a device |
| 9 | Drills you found tricky are listed and can be practised again | Row "Ear weak points and review due" (open) |
| 10 | Singing is not measured, self-reported | `assets/l10n/en.json` "SELF-REPORTED" |
| 11 | Free tuner, auto, manual, chromatic, Drop D, DADGAD | Row "Tuner" (open); `assets/l10n/en.json` "Drop D", "DADGAD"; `lib/app/screens/library_screen.dart:219` ("a free tool") |
| 12 | Setup wizard (placement, room noise, latency, tuning) | Row "Setup wizard and room calibration" (open) |
| 13 | Left-handed view, colour-blind-friendly colours, shapes and symbols | Row "Settings: ... left-handed and colour-blind display" (open); `test/practice_display_test.dart` |
| 14 | App and course text in 14 languages | Row "14 languages" (open) |
| 15 | Level 1 of each course free, no account needed; later levels need a membership, monthly and yearly; prices shown in store and app | `lib/app/course_access.dart:15-18`; `docs/support/FAQ.md` answer 4; row "One subscription, monthly and yearly" (open). No price, currency or trial length is written. |
| 16 | Sound analysed on device, nothing leaves the phone, own recording off by default and deleted on next run or leaving | Row "Recording of own playing" (open); `PRIVACY-DECLARATIONS-2.0.md` table 1 rows 13 and 14. Row 13 states its own limits (no on-device capture, native code not covered by the test). Wording carried over unchanged from the 1.0.2 and 1.0.3 text; not verified beyond that table. |
| 17 | Payment and renewal paragraph, terms and privacy links | Unchanged from the 1.0.3 text; the Play variant is in `$descriptionPlayPaymentParagraph` |
