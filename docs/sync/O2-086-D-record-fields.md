# O2-086-D · The four record fields the merge still needs

2026-12-22 · Design only; nothing here is built. Read at app main `8f3e1b76`. It answers gaps 1 to 4 in the header of `rust/src/sync/merge.rs:22-31`. The rule itself is the roadmap table 5.2.

Short names: **P** `lib/app/practice/loop/practice_progress_store.dart` · **O** `lib/app/practice/loop/practice_outcome.dart` · **T** `lib/app/test_flow/test_flow_store.dart` · **S** `lib/app/test_flow/test_flow_screen.dart` · **X** `lib/app/progress_export.dart` · **M** `rust/src/sync/merge.rs`.

## 1. Best attempt as one unit
**Today.** `withRun` raises accuracy, heard share and tempo separately (P:98-105), also from a stopped or looped run (P:101-102; such a run only fails the gate, O:285-289). So the three can come from three runs. The merge then takes all three from the record with the higher tempo (M:84-85).

**Recommendation.** Add the best real attempt next to the three old numbers. It keeps note counts, not percentages, so Dart and Rust compare the same whole numbers without rounding.

```
"bests": [ { "criteria": 1, "kind": "passed", "bpm": 90,
             "correct": 29, "different": 2, "unheard": 1, "at": "<UTC ISO 8601>" } ]
```
At most one entry per `criteria` (int, from 1). `kind`: `passed` (gate passed), `full` (whole run, gate not passed), `partial` (stopped, looped or waiting). `bpm` in beats per minute; the counts are notes. Accuracy = correct / (correct + different); heard = (correct + different) / all, as in O:217-221.

**Merge.** Per `criteria`, the better attempt wins whole: `passed` > `full` > `partial`; among passed ones higher tempo, then accuracy, then heard; among the others correct / all, then heard, then tempo; then more notes, then the earlier `at`. The old three: the higher value of each field, so a shown number never falls through a merge.

**Old combined best.** It stays in `bestAccuracy`, `bestHeard`, `bestBpm`, understood as three separate highs. It never becomes an entry of `bests` and is never compared with one; `bests` is empty until the first run in the new format.

**Rejected.** Marking the old three as one "legacy attempt": that is the invented record the roadmap forbids. The present merge of the old three: a shown accuracy can fall (M:24-26).

**Test.** Phone A: `passed`, 120, 85 %. Phone B: `passed`, 60, 100 %. The best attempt is 120 with 85 %, never 120 with 100 %. A `full` run at 140 with 40 % beats neither.

## 2. Criteria version
**Today.** There is none. The rules are in several places: accuracy per level and heard share (O:59, O:85-90), rhythm window and share (`practice_rhythm.dart:18-21`), drill share (`lib/app/drill/drill_session.dart:8`), each lesson's tempo and minimum (O:101-104).

**Recommendation.** One constant `practiceCriteriaVersion = 1` beside `PassCriteria`. Whoever changes one of those rules, or how a note is judged, raises it in the same pull request. A test holds the present rule values together with the number and turns red when the values change alone. It cannot see a change in how notes are judged; that stays a review question.

**Stored.** `criteria` in each `bests` entry, on a measured lesson check (`tuner_check`, `drill_pass`, `test_pass`) and on a test part; `passedCriteria` and `completedCriteria` beside the two passes. Int, or null = "from before versions", which is not version 1. A self-report has none.

**Merge.** Best attempts are chosen only inside one version; every version's entry is kept. A pass, a check or a part keeps the version it was reached with and is **never** taken back by a newer one. If time and tempo of two passes are equal, the higher version is kept; null is lowest.

**Rejected.** An automatic hash of the rules: it has no order, so nobody can say which is newer. Known limit: if a lesson's notes change under the same id, old and new attempts are still compared; its passes stay, as today.

**Test.** Version 1 has 120 bpm, version 2 has 80 bpm: both entries stay after the merge, and the lesson passed under version 1 stays passed and keeps the next one open.

## 3. Run counter per device
**Today.** One number, raised by one per run (P:100); the merge takes the larger (M:95). The app has no stored device id. The unused K16 code expects random ids per install and account, "not hardware or advertising identifiers" (`lib/app/sync/lesson_progress_sync.dart:194-196`), but nothing makes one.

**Recommendation.** In the file header: `"deviceId": "<random UUID v4, lower case>"`. In each record, instead of `runs`: `"runsBase": 4, "runsByDevice": {"<id>": 1}` (whole numbers, 0 or more). Shown runs = base + sum of the map. A run raises only this device's own entry.

**Merge.** Base: the larger. Map: the larger per id. The base is set once, when a record in the old format is read, and never again. **A total is never read back as a base.**

**Where the id comes from.** `Random.secure()`, on the first write, inside the progress file itself. That file lies in the folder of one account or in the guest root (P:303-307, `lib/app/account_data_directory.dart:14-23`), so guest and each account have different ids, no id links two accounts, and no extra file is needed.

| Case | Result |
|---|---|
| Reinstall, file lost or damaged, progress reset | New id. The old id's count comes back with the server record and stays as it is. |
| Backup restored on a second phone (the Android rules exclude other files, not this one: `android/app/src/main/res/xml/backup_rules.xml:12-19`; iOS not verified) | Both phones have one id. The larger count wins: a lower limit, never too many. When a phone receives a higher count for its own id than it holds, it takes a new id for later runs. |
| Account change | The other folder, the other id. Nothing moves. |
| Guest work added to an account | The guest id's entries join the account's map; adding it twice changes nothing. Two old bases give the larger, not the sum. |
| Missing or malformed `deviceId` | A new id. Never a reason to set the file aside. |

**Rejected.** Adding the old totals of two phones: copies and separate work cannot be told apart. One id per phone for all accounts: guest and account counts would hide each other.

**Tests.** Base 4 on both phones, one run each: 6, also after three repeats and in any order. Counter-example: an export says `runs: 6` (base 4 + 2). Read as base 6 and merged into that account it would give 8. No import exists today (`decode` only checks the copy, `lib/app/screens/progress_export_card.dart:34`); whoever builds one must not merge `runs`.

## 4. Passed sections of a test
**Today.** `v1_test_flow.v1.json` holds index, passed and time per part (T:20-28). A passed part stays passed (T:162-165). The test counts only when the lesson check `test_pass` is written (S:212-217). The merge does not know the parts (M:31).

**Recommendation.** Put the parts into the merged record of the lesson: `"parts": [{"index": 2, "passed": true, "at": "<UTC>", "criteria": 1}]`. On the phone they stay in their own file.

**Merge.** Per index: passed beats not passed; two passes keep the earlier (then the higher version); two failures keep the later. An index the app does not know is kept and not counted.

**After a merge.** Dart, which knows the required parts, writes `test_pass` when all of them are passed. Its time is the latest of the required parts' pass times, so every phone writes the same. Its version is the lowest among those parts (null if one has null).

**The index is the identity,** because a section has no id (`lib/app/curriculum/v1_lesson.dart:450-475`). The order in the three tests with parts has not changed since they came (`0f283af6`). A test must pin index, kind and task of each part: new parts only at the end, no reordering, no reuse of an index.

**Rejected.** Sending only `test_pass`: parts passed on two phones would never add up. Ids in the lesson files: old records hold only indexes, so the order must be pinned anyway.

**Tests.** Phone A passed parts 0 to 3, phone B the other required parts: the test is passed, with the same time on both. Counter-example: a part inserted at index 2 would give the old pass to a task nobody did; the pin test must turn red.

## 5. Old files, older apps, export
- **Format number.** All three files go to `schemaVersion: 2`, each with its first new write. Reading alone rewrites nothing.
- **Old file (1).** `runs` becomes `runsBase`; versions are null; `bests` is empty; everything else is taken as it is. The old rule "no `completedAt` key means the pass was a completion" (P:69-85) is for format 1 **only**. In format 2, in the server record and at the bridge a missing key means "not completed"; otherwise a sender that drops empty keys invents a completed lesson (own test).
- **Older app, newer file.** 1.0.2 and 1.0.3 refuse any other number before they write (`practice_progress_store.dart:151` and `:299`, `test_flow_store.dart:77` on both release branches): the file stays whole. Main since O2-087 shows its "newer version" state and does not write (P:200-202, P:376-377, T:91).
- **Why not stay at 1 with extra keys.** An older app would drop them on its next write. Base 4 + 3 runs becomes a plain 8 after one more run, is read later as base 8, and merges with the server's 3 to 11 instead of 8.
- **Trap.** `isNewerSchema` means "above 1" for everyone (P:164-165) and is also used by the export (X:117), the ear weak-point file and the weekly goal. Give it the highest number each file knows; do not raise the 1 for all.
- **Export.** It keeps its field list and its number 1. `runs` is written as the total. No device id (X:11-13). `bests` and versions are added together with the display change below.

## 6. What the learner sees
- **The format step changes no shown number.** Screens go on reading the old three (`lib/app/stage/path_layer.dart:557-615`, `lib/app/stage/stage_suggestion.dart:17-26`), and those go on growing as today.
- **After syncing,** runs and highs can only rise; parts from two phones can complete a test and open the next level.
- **Before sync is switched on,** the progress page must show one real attempt. Otherwise the row mixes two phones: 120 bpm from one, 100 % from the other. This can lower a shown accuracy, so it is a **founder question**. Recommendation: show the best attempt of the newest version once it is passed and at least as fast as the old best tempo, or once there is any attempt if no old tempo exists; until then the old three.
- **Stored data on phones:** the change is lossless but one-way, so it is the second **founder question**. Recommendation: yes. Data on the server: none of this exists there yet.

## 7. What the server record needs (O2-082, O2-083)
1. Key: owner (from the verified session, never from the request), app, course, lesson.
2. `generation` and `deleted`; a lower generation is refused.
3. A server version number per record. A write names the version it read; an old one gets a conflict answer, and the phone merges again.
4. A server order number for "last opened lesson"; the phone's clock is not used for it.
5. An operation id, accepted once.
6. The payload with its own `format` number: base, map per device id, old three highs, `bests`, both passes with version, check with version, `parts`, `lastRunAt`; the writing device id and time. No e-mail, purchase, sound or phone model. The server does not merge.
7. Limits on size and values. If a record has too many device ids, the new device's runs are not counted; nothing else is refused and no id is folded into the base.

## 8. Order
1. **O2-085-T1, format.** Sections 1 to 5 in Dart and Rust. In Rust the old highs need millionths (rounded) instead of thousandths: 84.49 % would turn into 84.5 %, shown as 85 % (`lib/app/stage/path_layer.dart:420`). No screen changes.
2. **O2-086, bridge.** Carries exactly this record. Names, not enum numbers; an unknown `kind`, evidence or higher `format` is an error before the merge.
3. **O2-088, queue,** after O2-083: sending, the new id after a restore, `test_pass` after a merge. It also needs a place for `generation` on the phone: today a reset simply deletes the files (`lib/app/screens/settings_screen.dart:548-570`), so the next sync would bring everything back. The display change comes before the switch is turned on.

A field added after format 2 has been in a store release needs format 3.

**Not verified:** iOS backup behaviour, the screens of 1.0.2 and 1.0.3 with a newer file, anything on two real phones (O2-109).
