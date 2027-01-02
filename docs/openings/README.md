# What changes on the day a switch opens

Some parts of the app are built and closed. Each has one switch in `lib/app/ostinato_release_policy.dart`. When a switch is turned on, some of our texts stop being true. The texts for that day are written here beforehand, in 14 languages, so that nobody has to write them in a hurry. Nothing in this folder is shown in the app or the stores while the switch is off.

- `slots.json`: the switches by a short name, and for each text the kind of file it stands in and the switches it follows. A text without a switch (`faq-14`, the age answer) has only its `closed` wording: it is held as it stands.
- `<language>.json`: each text as it stands today (`closed`) and as it will stand (`voice`, `voice+piano`, ...).
- `tool/opening_texts.dart`: puts the right one in its place. It never touches a switch.
- `test/openings_test.dart` and `test/o2_122_support_answers_test.dart` read all of it in every run: the texts that stand fit the switches, the waiting ones can be put in their place and taken back, and their numbers, buttons, addresses and lengths are right.

These texts were written and read by our own sessions. No person outside read them, and no native speaker.

## Opening something

1. Turn the switch on in `lib/app/ostinato_release_policy.dart`. `test/openings_test.dart` turns red.
2. `dart run tool/opening_texts.dart --write`. The support answers, the store texts and the iOS microphone text now fit the switch.
3. The app's own texts follow the switch by themselves (`lib/app/opening_copy.dart`, `V1CourseCopy.reasonPianoNow`, the titles and intros of the voice and piano lists, the voice rest day of the weekly goal in `lib/app/retention/weekly_goal_card.dart`). These waiting texts are part of the app package today, shown nowhere.
4. Update the `Source:` lines of the changed answers in `docs/support/FAQ.md`, `docs/store/PRIVACY-DECLARATIONS-2.0.md` and `docs/store/RELEASE-REVIEW.md`. They are written for us, not for users, and name the switch they depend on.
5. For a course: add its short name (`voc`, `pno`) by hand to `AppTranslationsDelegate.shippedCourseCatalogs` in `lib/app/app_translation_catalog.dart`. That file must not read the switch (DSP layer guard); `test/openings_test.dart` stays red until the name stands there.
6. Publish the support page and the store texts together with the version that carries the open switch, not before it.
7. Turn the pins of the closed state around: `o2_115_release_fields_test` (courses, sync, keyboard), `o2_091_temporary_switches_test` (sync), `o2_057_age_question_test` (age question), and the test file of the part itself.

When a switch is taken out for good later, its texts here have done their work: take its name out of `slots.json` with it, and the variants without it out of the language files.

A switch that is taken out while its part stays closed (the parent path under 13, O2-091) must leave `slots.json` in the same change: the tool counts a name whose constant is gone as open. Its waiting texts go out and the closed ones stay.

If a text here is changed by hand in its public file, change `closed` here too: the test says which one.

## The voice and piano courses need more than the switch

The voice course and the piano course are open since 2026-12-31. The lesson files of a closed course are not in the package. Together with the switch:

- `pubspec.yaml`: `content/v1/voc/` or `content/v1/pno/`, and the 12 files `assets/l10n/<language>.voc.json` or `.pno.json` beside the ones of the open courses, with the same transformer.
- `voc` or `pno` in `SHIPPED` of `tool/split_l10n_courses.py`, then `python3 tool/split_l10n_courses.py`; the folder in `packagedContentDirectories` of `tool/build_guitar_integrity_manifest.dart`, then `python3 tool/lesson_tool.py sync` and `python3 tool/count_lessons.py`; and the tests that name exactly the open courses: `two_courses_only_test`, `v1_paywall_test`, `v1_store_scope_test`, `l10n_course_files_test`, `o2_166_old_progress_test`, `lesson_counts_test`, `content_packaging_manifest_test`, `content_truth_guard_test`, `module_gate_checkpoint_test`, `course_trial_test`, `ost_017_lesson_label_test`, `guitar_course_smoke_test` (screen test).
- The size: `android.l10n_total` in `tools/size_baseline.v1.json` holds all language files together. The piano files fitted only after the packaged files were made smaller (`tool/l10n_compact/compact_json.dart`); a course more needs a look at the number first (`docs/gates/BOYUT-BUTCE.md`).
- The piano course and the keyboard by cable and by Bluetooth (`ostinatoMidiKeyboardAvailable`, `ostinatoMidiBluetoothAvailable`) open together, never one without the others: the piano lessons say that a connected keyboard can be used, and no other lesson takes one. `test/openings_test.dart` holds this.
- `pno-s1-m01-06` (microphone and piano check) measures and keeps the tuning offset of the piano (`lib/app/piano/piano_tuning_screen.dart`). Its limits and what was measured stand in `docs/piano/TUNING-CHECK-LIMITS.md` and `TUNING-CHECK-RESULTS.md`. Measured on made-up sounds only: class F, the recorded piano, is open, and no real piano and no phone was tried.

If a course gains or loses a lesson before it opens, `test/openings_test.dart` turns red until the numbers in the waiting store texts follow.
